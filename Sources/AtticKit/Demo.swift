import CoreGraphics
import Foundation
import AtticCore

/// A demo library for README screenshots: illustrated scenes drawn in code
/// (no real or downloaded photos), with designed analysis so every section
/// has something to show. `Attic --make-demo <dir>`, then run with ATTIC_FIXTURE.
public enum Demo {
    enum Kind { case beach, friends, dog, mountain, city, sunset, food, park }

    struct Shot {
        let id: String; let kind: Kind; let seed: Int; let day: Double; let minute: Double
        var shift = 0.0; var blur = false; var people = 0; var look = 0; var w = 4032; var h = 3024
        var fav = false; var lat: Double? = nil; var lon: Double? = nil
        var faceMin: Double? = nil; var aesthetic = 0.1
    }

    static let t0 = Date(timeIntervalSince1970: 1_775_210_400) // 3 Apr 2026
    static let home = (48.86, 2.35), coast = (43.70, 7.26), alps = (45.92, 6.87)

    static var shots: [Shot] {
        var s: [Shot] = []
        // Retakes: five tries at two friends on the beach. #2 blinked, #3 is
        // blurred, in #4 someone looks away.
        for i in 0..<5 {
            s.append(Shot(id: "RT\(i)", kind: .friends, seed: 1, day: 2, minute: Double(i), shift: [0.03, 0, -0.04, 0.02, 0][i],
                          blur: i == 2, people: 2, look: [0, 1, 0, 2, 0][i], w: 3024, h: 4032, lat: coast.0, lon: coast.1,
                          faceMin: [0.55, 0.15, 0.3, 0.35, 0.75][i], aesthetic: 0.2 + 0.05 * Double(i)))
        }
        // Retakes: three shots of the same lunch.
        for i in 0..<3 {
            s.append(Shot(id: "FD\(i)", kind: .food, seed: 2, day: 1, minute: 60 * 5 + Double(i), shift: [-0.12, 0.09, 0][i], blur: i == 1,
                          w: 3024, h: 4032, lat: coast.0, lon: coast.1, aesthetic: 0.1 + 0.1 * Double(i)))
        }
        // Retakes: the dog, who will not sit still.
        for i in 0..<4 {
            s.append(Shot(id: "DG\(i)", kind: .dog, seed: 3, day: -33, minute: 600 + Double(i) * 0.3, shift: [0.05, 0, -0.07, 0.02][i], blur: i == 0,
                          look: [0, 0, 2, 1][i], w: 3024, h: 4032, lat: home.0, lon: home.1, aesthetic: [0.1, 0.5, 0.2, 0.15][i]))
        }
        // Retakes: the summit.
        for i in 0..<3 {
            s.append(Shot(id: "SM\(i)", kind: .mountain, seed: 4, day: -79, minute: 300 + Double(i), shift: [0, 0.05, -0.04][i], blur: i == 2,
                          people: 2, w: 3024, h: 4032, lat: alps.0, lon: alps.1, aesthetic: [0.5, 0.2, 0.2][i]))
        }
        // A beach trip: different scenes over three days.
        for (i, seed) in [11, 12, 13, 14, 15].enumerated() {
            s.append(Shot(id: "BT\(i)", kind: i == 3 ? .sunset : .beach, seed: seed, day: Double(i / 2), minute: 180 + Double(i) * 97,
                          people: i % 2, fav: i == 3, lat: coast.0 + 0.01 * Double(i), lon: coast.1, aesthetic: 0.15 * Double(i)))
        }
        // A mountain weekend in January.
        for (i, seed) in [21, 22, 23, 24].enumerated() {
            s.append(Shot(id: "MT\(i)", kind: .mountain, seed: seed, day: -80 + Double(i / 2), minute: 120 + Double(i) * 110,
                          people: i == 1 ? 1 : 0, lat: alps.0, lon: alps.1, aesthetic: 0.1 * Double(i)))
        }
        // A city evening at home.
        for (i, seed) in [31, 32, 33].enumerated() {
            s.append(Shot(id: "CT\(i)", kind: .city, seed: seed, day: -30, minute: 1140 + Double(i) * 20,
                          lat: home.0, lon: home.1, aesthetic: 0.1 * Double(i)))
        }
        // Duplicates: a sunset, a peak and a street, each re-saved small from a
        // messaging app months later.
        for (i, (kind, seed, day)) in [(Kind.sunset, 41, -200.0), (.mountain, 42, -260), (.city, 43, -320)].enumerated() {
            s.append(Shot(id: "DUP\(i)A", kind: kind, seed: seed, day: day, minute: 1200, w: 3024, h: 4032, lat: home.0, lon: home.1))
            s.append(Shot(id: "DUP\(i)B", kind: kind, seed: seed, day: 165 - Double(i) * 40, minute: 600, w: 960, h: 1280, lat: home.0, lon: home.1))
        }
        // Everyday photos at home, one every few days: they make home home.
        for i in 0..<14 {
            s.append(Shot(id: "PK\(i)", kind: .park, seed: 50 + i, day: -40 - Double(i * 7), minute: 600, lat: home.0, lon: home.1))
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
            var img = draw(sp, w: w, h: h)
            if sp.blur { img = Fixture.boxBlur(img, radius: 8) }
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
        let labels: [String: Double] = switch sp.kind {
        case .beach, .friends, .sunset: ["beach": 0.8, "ocean": 0.6]
        case .mountain: ["mountain": 0.8, "hiking": 0.5]
        case .city: ["cityscape": 0.7]
        case .food: ["food": 0.9]
        case .park, .dog: ["garden": 0.4]
        }
        return Features(print: v, dhash: sp.id.hasPrefix("DUP") ? 0xC0FFEE + UInt64(sp.seed) : UInt64(n + 1) &* 0x9E3779B97F4A7C15,
                        faces: sp.people, faceMin: sp.people > 0 ? (sp.faceMin ?? 0.6) : nil, aesthetic: sp.aesthetic,
                        sharpness: sp.blur ? 15 : 160, clipped: 0.01, labels: labels)
    }

    /// The five tries at one photo, the keeper last, for the welcome page.
    static func friends() -> [CGImage] {
        shots.filter { $0.kind == .friends }.map { sp in
            let img = draw(sp, w: 540, h: 720)
            return sp.blur ? Fixture.boxBlur(img, radius: 6) : img
        }
    }

    /// One scene at the size Attic looks at photos, for the benchmark.
    static func sample() -> CGImage { draw(shots[0], w: Analyzer.thumbPixels, h: Analyzer.thumbPixels * 3 / 4) }

    // MARK: drawing

    static func draw(_ sp: Shot, w: Int, h: Int) -> CGImage {
        var rng = SplitMix(seed: UInt64(sp.seed) &* 0x9E3779B97F4A7C15)
        let p = Painter(w: w, h: h, shift: sp.shift)
        switch sp.kind {
        case .beach:
            p.beach(&rng)
            p.parasol(sp.people > 0 ? 0.3 : 0.2 + rng.unit() * 0.5, 0.16, 0.1, [0xE4572E, 0xF2A93B, 0x2A6F97][sp.seed % 3])
            for n in 0..<sp.people { p.figure(0.55 + 0.13 * Double(n), 0.1, 0.34, n == 0 ? Painter.mia : Painter.sam) }
        case .friends:
            p.beach(&rng, horizon: 0.62)
            p.portrait(Painter.sam, 0.66, 0.6, 0.145, eyes: sp.look == 2 ? .away : .open, smile: sp.look == 2 ? 0.3 : 1)
            p.portrait(Painter.mia, 0.34, 0.53, 0.14, eyes: sp.look == 1 ? .shut : .open, smile: sp.look == 1 ? 0.4 : 1)
        case .dog:
            p.park(&rng)
            p.dog(0.5, 0.5, 0.19, eyes: sp.look == 1 ? .shut : sp.look == 2 ? .away : .open)
        case .sunset: p.sunset(&rng)
        case .mountain:
            p.mountains(&rng)
            for n in 0..<sp.people { p.figure(0.6 + 0.11 * Double(n), 0.07, 0.27, n == 0 ? Painter.sam : Painter.mia) }
        case .city: p.city(&rng)
        case .food: p.lunch()
        case .park: p.park(&rng)
        }
        return p.ctx.makeImage()!
    }
}
