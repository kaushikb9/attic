import AppKit
import SwiftUI

/// Thumbnails from the photo source, cached in memory. Local only: a photo
/// that is only in iCloud shows a placeholder rather than downloading.
@MainActor
public final class ThumbnailStore {
    private let cache = NSCache<NSString, NSImage>()
    let source: PhotoSource
    public init(source: PhotoSource) { self.source = source; cache.countLimit = 800 }

    public func cached(_ id: String, _ px: Int) -> NSImage? { cache.object(forKey: "\(px):\(id)" as NSString) }

    public func load(_ id: String, _ px: Int) async -> NSImage? {
        if let hit = cached(id, px) { return hit }
        let source = source
        guard let cg = await Task.detached(priority: .userInitiated, operation: {
            await source.thumbnail(id, maxPixels: px, allowNetwork: false).map(Self.ready)
        }).value else { return nil }
        let img = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(img, forKey: "\(px):\(id)" as NSString)
        return img
    }

    /// Decoded, in the layout the screen wants. Left as it came, the decoding
    /// waits for the first draw and happens on the thread that answers clicks.
    nonisolated static func ready(_ img: CGImage) -> CGImage {
        guard let c = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: img.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return img }
        c.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        return c.makeImage() ?? img
    }
}

struct Thumb: View {
    let id: String
    var px = 400
    /// Width / height of the tile. The photo fills it and is cropped to it.
    var aspect: CGFloat = 3 / 4
    @Environment(ThumbnailStoreBox.self) private var store
    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .background(Theme.line)
            .overlay {
                if let img = image ?? store.store.cached(id, px) {
                    Image(nsImage: img).resizable().scaledToFill()
                } else if failed {
                    Image(systemName: "icloud").foregroundStyle(Theme.muted)
                        .help("Only in iCloud. Open it once in Photos to bring it to this Mac.")
                }
            }
            .clipped()
            .task(id: id) {
                if image == nil { image = await store.store.load(id, px); failed = image == nil }
            }
    }
}

/// A single photo shown whole, for the zoom sheet.
struct Zoomed: View {
    let id: String
    @Environment(ThumbnailStoreBox.self) private var store
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
            } else { ProgressView() }
        }
        .task(id: id) { image = await store.store.load(id, 1600) }
    }
}

/// Environment carrier (NSCache is not Observable).
@Observable @MainActor
public final class ThumbnailStoreBox {
    public let store: ThumbnailStore
    public init(_ store: ThumbnailStore) { self.store = store }
}
