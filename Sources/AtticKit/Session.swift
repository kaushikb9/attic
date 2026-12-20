import AtticCore
import Foundation
import Observation

/// What the window is showing: your library, or the illustrated demo photos.
@MainActor @Observable
public final class Session {
    public private(set) var model: AppModel
    public private(set) var thumbs: ThumbnailStoreBox
    public private(set) var isDemo = false

    public init(_ model: AppModel) {
        self.model = model
        thumbs = ThumbnailStoreBox(ThumbnailStore(source: model.source))
    }

    /// The app. ATTIC_START=welcome or demo opens there instead of your
    /// library, so checks can walk the first launch on any Mac.
    public static func live() -> Session {
        let s = Session(.live())
        switch ProcessInfo.processInfo.environment["ATTIC_START"] {
        case "welcome": s.model.phase = .welcome
        case "demo": s.tryDemo()
        default: break
        }
        return s
    }

    /// Everything the demo writes, its export included, goes in a temporary folder.
    public func tryDemo() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("attic-demo-\(UUID().uuidString)")
        do {
            let source = FolderSource(dir: try Demo.make(at: dir.appendingPathComponent("library")))
            let m = AppModel(source: source, store: StateStore(url: dir.appendingPathComponent("state.json")),
                             analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: dir.appendingPathComponent("best-of")))
            m.section = .retakes  // the one that shows best what Attic does
            show(m, demo: true)
        } catch {
            model.message = "Could not draw the demo photos: \(error.localizedDescription)"
        }
    }

    /// Asks macOS for your photos if it hasn't yet, then scans.
    public func useMyPhotos() async {
        if isDemo { show(.live(), demo: false) }
        await model.begin()
    }

    private func show(_ m: AppModel, demo: Bool) {
        model = m; isDemo = demo
        thumbs = ThumbnailStoreBox(ThumbnailStore(source: m.source))
    }
}
