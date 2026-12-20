import AtticCore
import Foundation

/// `Attic --privacy-check`: tries to do what Attic promises it can't, and says
/// what happened. Run it on the app you installed:
///   /Applications/Attic.app/Contents/MacOS/Attic --privacy-check
/// No photos are opened and nothing is sent but one request for apple.com's front page.
public enum PrivacyCheck {
    /// Exit code: 0 the Mac blocked it, 1 something got out.
    public static func run() -> Int32 {
        let blocked = !reaches(URL(string: "https://www.apple.com")!)
        print("internet: " + (blocked ? "blocked" : "REACHED"))
        print("sandbox: " + (ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] ?? "none"))
        return blocked ? 0 : 1
    }

    /// `Attic --export-check`: exports and renames a demo event in a new folder
    /// inside Pictures, then removes it. Inside the sandbox Pictures is a link
    /// and a permission, so this can break while every unsandboxed test passes.
    @MainActor
    public static func export() async throws {
        let id = "attic-check-\(UUID().uuidString)"
        let root = Exporter.defaultRoot.deletingLastPathComponent().appendingPathComponent(id)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(id)
        defer { try? FileManager.default.removeItem(at: root); try? FileManager.default.removeItem(at: dir) }
        let m = AppModel(source: FolderSource(dir: try Demo.make(at: dir)), store: StateStore(url: dir.appendingPathComponent("state.json")),
                         analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: root))
        await m.start()
        guard let e = m.events.first else { throw AtticError("the demo has no events") }
        await m.export(e)
        await m.rename(e, to: "Renamed")
        guard let folder = m.exportFolder(e), folder.lastPathComponent.hasSuffix("renamed"),
              !folder.path.contains("/Containers/"),
              try FileManager.default.contentsOfDirectory(atPath: folder.path).filter({ $0.hasSuffix(".jpg") }).count == m.picked(e).count
        else { throw AtticError(m.message ?? "the exported folder is wrong") }
    }

    static func reaches(_ url: URL) -> Bool {
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var got = false
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        URLSession(configuration: config).dataTask(with: url) { _, r, _ in got = r != nil; done.signal() }.resume()
        _ = done.wait(timeout: .now() + 10)
        return got
    }
}
