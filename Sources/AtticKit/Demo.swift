import AtticCore
import CoreGraphics
import CoreImage
import Foundation
import ImageIO

/// The demo library: real, public-domain photos (Resources/Demo, with credits)
/// and designed analysis, so every section has something to show. The welcome
/// page opens it; `Attic --make-demo <dir>` writes it for ATTIC_FIXTURE.
public enum Demo {
    /// What went wrong with a try. Each retake group is one photo, spoiled the
    /// ways a hurried hand does it.
    enum Slip { case none, blur, dark, tilt, close }

    struct Shot {
        let id: String; let photo: String; let day: Double; let minute: Double
        var slip = Slip.none
        /// Where to centre a crop, 0 to 1 from the left and from the bottom.
        var x = 0.5, y = 0.5
        var shift = 0.0; var w = 4032; var h = 3024
        var fav = false; var lat: Double? = nil; var lon: Double? = nil
        var aesthetic = 0.1
    }

    static let t0 = Date(timeIntervalSince1970: 1_775_210_400) // 3 Apr 2026
    static let home = (48.86, 2.35), coast = (43.70, 7.26), alps = (45.92, 6.87)

    static var shots: [Shot] {
        var s: [Shot] = []
        func tries(_ id: String, _ photo: String, day: Double, minute: Double, at: (Double, Double), _ slips: [Slip], x: Double = 0.5, y: Double = 0.5) {
            for (i, slip) in slips.enumerated() {
                s.append(Shot(id: "\(id)\(i)", photo: photo, day: day, minute: minute + Double(i), slip: slip, x: x, y: y,
                              shift: [0.03, 0, -0.04, 0.02, 0][i], w: 3024, h: 4032, lat: at.0, lon: at.1,
                              aesthetic: slip == .none ? 0.6 : slip == .blur || slip == .dark ? 0.5 : 0.1))
            }
        }
        tries("RT", "terrier", day: 2, minute: 0, at: coast, [.blur, .close, .dark, .tilt, .none], y: 0.8)
        tries("FD", "pasta", day: 1, minute: 60 * 5, at: coast, [.tilt, .blur, .none], y: 0.75)
        tries("DG", "puppy", day: -33, minute: 600, at: home, [.blur, .none, .dark, .close], x: 0.55)
        tries("SM", "lake", day: -79, minute: 300, at: alps, [.none, .tilt, .blur], x: 0.6)
        // A beach trip: different scenes over three days.
        for (i, name) in ["beach-umbrella", "beach-rocks", "beach-stripes", "beach-sunset", "beach-cove"].enumerated() {
            s.append(Shot(id: "BT\(i)", photo: name, day: Double(i / 2), minute: 180 + Double(i) * 97, x: [0.7, 0.35, 0.3, 0.45, 0.6][i],
                          fav: i == 3, lat: coast.0 + 0.01 * Double(i), lon: coast.1, aesthetic: 0.15 * Double(i)))
        }
        // A mountain weekend in January.
        for (i, name) in ["mountain-snow", "mountain-meadow", "mountain-dawn", "mountain-ice"].enumerated() {
            s.append(Shot(id: "MT\(i)", photo: name, day: -80 + Double(i / 2), minute: 120 + Double(i) * 110,
                          lat: alps.0, lon: alps.1, aesthetic: 0.1 * Double(i)))
        }
        // A city evening at home.
        for (i, name) in ["city-dusk", "city-lights", "city-bridge"].enumerated() {
            s.append(Shot(id: "CT\(i)", photo: name, day: -30, minute: 1140 + Double(i) * 20, x: [0.6, 0.5, 0.65][i],
                          lat: home.0, lon: home.1, aesthetic: 0.1 * Double(i)))
        }
        // Duplicates: each re-saved small from a messaging app months later.
        for (i, (name, day)) in [("sunset-purple", -200.0), ("fjord", -260), ("city-river", -320)].enumerated() {
            s.append(Shot(id: "DUP\(i)A", photo: name, day: day, minute: 1200, w: 3024, h: 4032, lat: home.0, lon: home.1))
            s.append(Shot(id: "DUP\(i)B", photo: name, day: 165 - Double(i) * 40, minute: 600, w: 960, h: 1280, lat: home.0, lon: home.1))
        }
        // Everyday photos at home, one every few days: they make home home.
        // No section shows them.
        for i in 0..<14 {
            s.append(Shot(id: "PK\(i)", photo: "puppy", day: -40 - Double(i * 7), minute: 600, lat: home.0, lon: home.1))
        }
        return s
    }

    @discardableResult
    public static func make(at dir: URL) throws -> URL {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var assets: [Asset] = [], feats: [String: Features] = [:]
        for (n, sp) in shots.enumerated() {
            let id = "\(sp.id)/L0/001"
            let w = sp.w > sp.h ? 1200 : 900, h = w * sp.h / sp.w
            let img = try picture(sp, w: w, h: h)
            try Fixture.write(img, to: dir.appendingPathComponent(FolderSource.file(for: id)), lat: sp.lat, lon: sp.lon)
            assets.append(Asset(id: id, date: t0.addingTimeInterval(sp.day * 86400 + sp.minute * 60), width: sp.w, height: sp.h,
                                favorite: sp.fav, latitude: sp.lat, longitude: sp.lon))
            feats[id] = features(sp, n)
        }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = .prettyPrinted
        try enc.encode(assets).write(to: dir.appendingPathComponent("library.json"))
        try enc.encode(feats).write(to: dir.appendingPathComponent("features.json"))
        return dir
    }

    /// Designed analysis: retakes sit close on a circle, everything else apart.
    static func features(_ sp: Shot, _ n: Int) -> Features {
        var v = [Float](repeating: 0, count: 64)
        func near(_ k: Int) { v[k] = Float(cos(sp.shift * 2)); v[k + 1] = Float(sin(sp.shift * 2)) }
        switch sp.id.prefix(2) {
        case "RT": near(0)
        case "FD": near(2)
        case "DG": near(4)
        case "SM": near(6)
        case "DU": v[8 + Int(sp.id.dropFirst(3).prefix(1))!] = 1
        default: v[12 + n % 50] = 1
        }
        let labels: [String: Double] = switch sp.photo.split(separator: "-")[0] {
        case "beach", "sunset": ["beach": 0.8, "ocean": 0.6]
        case "mountain", "lake", "fjord": ["mountain": 0.8, "hiking": 0.5]
        case "city": ["cityscape": 0.7]
        case "pasta": ["food": 0.9]
        default: ["garden": 0.4]
        }
        return Features(print: v, dhash: sp.id.hasPrefix("DUP") ? 0xC0FFEE + UInt64(sp.id.dropFirst(3).prefix(1))! : UInt64(n + 1) &* 0x9E3779B97F4A7C15,
                        faces: 0, faceMin: nil, aesthetic: sp.aesthetic,
                        sharpness: sp.slip == .blur ? 15 : 160, clipped: sp.slip == .dark ? 0.5 : 0.01, labels: labels)
    }

    /// The five tries at one photo, the keeper last, for the welcome page.
    static func tries() -> [CGImage] { shots.prefix(5).compactMap { try? picture($0, w: 540, h: 720) } }

    /// One photo at the size Attic looks at photos, for the benchmark.
    static func sample() throws -> CGImage { try picture(shots[4], w: Analyzer.thumbPixels, h: Analyzer.thumbPixels * 3 / 4) }

    // MARK: pictures

    /// In the app, its own resources. Run from the repo (tests, scripts), the repo's.
    static let folder: URL = {
        let inApp = Bundle.main.resourceURL?.appendingPathComponent("Demo")
        return inApp.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil } ?? URL(fileURLWithPath: "Resources/Demo")
    }()

    private static let ci = CIContext()

    static func picture(_ sp: Shot, w: Int, h: Int) throws -> CGImage {
        guard let photo = CIImage(contentsOf: folder.appendingPathComponent(sp.photo + ".jpg")) else {
            throw AtticError("the demo photo \(sp.photo) is missing")
        }
        // Fill the frame, centred where the shot says, as close to it as the photo allows.
        let full = photo.extent, aspect = Double(w) / Double(h)
        let zoom = switch sp.slip { case .close: 1.5; case .tilt: 1.25; case .blur, .dark: 1.04; case .none: 1.0 }
        let cw = min(full.width, full.height * aspect) / zoom, ch = cw / aspect
        let y = sp.slip == .close ? sp.y - 0.25 : sp.y
        let crop = CGRect(x: min(max(full.width * sp.x - cw / 2, 0), full.width - cw), y: min(max(full.height * y - ch / 2, 0), full.height - ch), width: cw, height: ch)
        var img = photo
        switch sp.slip {
        case .tilt:
            let mid = CGAffineTransform(translationX: crop.midX, y: crop.midY)
            img = img.clampedToExtent().transformed(by: mid.inverted().concatenating(CGAffineTransform(rotationAngle: 0.14)).concatenating(mid))
        case .blur: img = img.clampedToExtent().applyingGaussianBlur(sigma: cw / 110)
        case .dark: img = img.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -2.2])
        case .close, .none: break
        }
        let scale = Double(w) / cw
        img = img.cropped(to: crop).transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY).concatenating(CGAffineTransform(scaleX: scale, y: scale)))
        guard let out = ci.createCGImage(img, from: CGRect(x: 0, y: 0, width: w, height: h), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) else {
            throw AtticError("the demo photo \(sp.photo) could not be drawn")
        }
        return out
    }
}
