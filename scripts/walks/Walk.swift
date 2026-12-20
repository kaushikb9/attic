import AppKit
import ApplicationServices

// Driving Attic from outside, through the accessibility API. Shared by the
// end-to-end walks and the demo GIFs.

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("attic-walks-\(UUID().uuidString)")
let template = root.appendingPathComponent("demo")
nonisolated(unsafe) var appURL = URL(fileURLWithPath: "dist/Attic.app")

/// Writes the demo library every walk gets a fresh copy of.
func makeDemo() throws {
    let make = Process()
    make.executableURL = appURL.appendingPathComponent("Contents/MacOS/Attic")
    make.arguments = ["--make-demo", template.path]
    make.standardOutput = FileHandle.nullDevice
    try make.run(); make.waitUntilExit()
}

struct Failure: Error, CustomStringConvertible { let description: String }

func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
}
func children(_ e: AXUIElement) -> [AXUIElement] { attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
/// What a person would read on an element: its value, title, description or help.
func words(_ e: AXUIElement) -> [String] {
    [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
        .compactMap { attr(e, $0) as? String }.filter { !$0.isEmpty }
}

/// One fresh launch: its own state folder, export folder and copy of the demo library.
final class Walk {
    let app: NSRunningApplication
    let ax: AXUIElement
    let home: URL, library: URL, best: URL

    init(script: String = "", start: String? = nil) throws {
        home = root.appendingPathComponent(UUID().uuidString)
        library = home.appendingPathComponent("library")
        best = home.appendingPathComponent("best-of")
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        try fm.copyItem(at: template, to: library)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.createsNewApplicationInstance = true
        config.addsToRecentItems = false
        config.environment = ["ATTIC_FIXTURE": library.path, "ATTIC_HOME": home.path, "ATTIC_BEST": best.path, "ATTIC_SCRIPT": script]
        if let start { config.environment["ATTIC_START"] = start }
        var launched: NSRunningApplication?, failure: Error?
        let opened = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { r, e in launched = r; failure = e; opened.signal() }
        opened.wait()
        guard let app = launched else { throw Failure(description: "could not open Attic: \(failure.map { "\($0)" } ?? "no app")") }
        self.app = app
        ax = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax, 3)
        try expect(start == "welcome" ? "Look through my photos" : "Duplicates", within: 15)  // the first page drew
    }

    func close() { app.forceTerminate() }

    var window: AXUIElement? { (attr(ax, kAXWindowsAttribute) as? [AXUIElement])?.first }

    func all(_ e: AXUIElement, _ depth: Int = 0) -> [AXUIElement] {
        depth > 40 ? [] : [e] + children(e).flatMap { all($0, depth + 1) }
    }

    func texts() -> [String] { window.map { all($0).flatMap(words) } ?? [] }

    /// Polls until `test` holds, like a person waiting for the screen to settle.
    func until(_ what: String, within s: Double = 4, _ test: () -> Bool) throws {
        let end = Date().addingTimeInterval(s)
        while Date() < end { if test() { return }; Thread.sleep(forTimeInterval: 0.1) }
        throw Failure(description: what + ". The window reads: " + texts().joined(separator: " | ").prefix(400))
    }

    func expect(_ s: String, within t: Double = 4) throws {
        try until("no \"\(s)\"", within: t) { texts().contains { $0.contains(s) } }
    }

    /// In any window, popovers included.
    func expectAnywhere(_ s: String) throws {
        try until("no \"\(s)\" in any window") { all(ax).contains { words($0).contains { $0.contains(s) } } }
    }

    func reject(_ s: String) throws {
        try until("still shows \"\(s)\"") { !texts().contains { $0.contains(s) } }
    }

    @discardableResult func element(_ label: String) throws -> AXUIElement {
        var found: AXUIElement?
        try until("nothing to press called \"\(label)\"") {
            found = window.flatMap { w in all(w).first { words($0).contains(label) && hasPress($0) } }
            return found != nil
        }
        return found!
    }

    func hasPress(_ e: AXUIElement) -> Bool {
        var names: CFArray?
        AXUIElementCopyActionNames(e, &names)
        return (names as? [String] ?? []).contains(kAXPressAction)
    }

    func press(_ label: String) throws {
        let e = try element(label)
        guard AXUIElementPerformAction(e, kAXPressAction as CFString) == .success else { throw Failure(description: "pressing \"\(label)\" failed") }
    }

    /// Selects a sidebar row by its name, as a click would.
    func sidebar(_ name: String) throws {
        var row: AXUIElement?
        try until("no sidebar row \"\(name)\"") {
            row = window.flatMap { w in all(w).first { attr($0, kAXRoleAttribute) as? String == kAXRowRole && all($0).contains { words($0).contains(name) } } }
            return row != nil
        }
        AXUIElementSetAttributeValue(row!, kAXSelectedAttribute as CFString, kCFBooleanTrue)
    }

    /// The number shown beside a sidebar row, or nil when it shows none.
    func count(_ name: String) -> Int? {
        guard let w = window, let row = all(w).first(where: { attr($0, kAXRoleAttribute) as? String == kAXRowRole && all($0).contains { words($0).contains(name) } })
        else { return nil }
        return all(row).flatMap(words).compactMap(Int.init).first
    }

    func expectCount(_ name: String, _ n: Int?) throws {
        try until("sidebar \(name) shows \(count(name).map(String.init) ?? "no count"), expected \(n.map(String.init) ?? "no count")") { count(name) == n }
    }

    /// Chooses a menu item, e.g. menu("Edit", "Undo").
    func menu(_ top: String, _ item: String) throws {
        guard let bar = attr(ax, kAXMenuBarAttribute).map({ $0 as! AXUIElement }),
              let title = children(bar).first(where: { words($0).contains(top) }),
              let entry = all(title).first(where: { attr($0, kAXRoleAttribute) as? String == kAXMenuItemRole && words($0).contains(item) })
        else { throw Failure(description: "no menu item \(top) ▸ \(item)") }
        guard AXUIElementPerformAction(entry, kAXPressAction as CFString) == .success else { throw Failure(description: "\(top) ▸ \(item) failed") }
    }

    /// Types into the focused text field and submits it.
    func enter(_ text: String) throws {
        var field: AXUIElement?
        try until("no text field") {
            field = window.flatMap { w in all(w).first { attr($0, kAXRoleAttribute) as? String == kAXTextFieldRole } }
            return field != nil
        }
        AXUIElementSetAttributeValue(field!, kAXValueAttribute as CFString, text as CFString)
        AXUIElementPerformAction(field!, kAXConfirmAction as CFString)
    }
}

func check(_ ok: Bool, _ what: String) throws { if !ok { throw Failure(description: what) } }
