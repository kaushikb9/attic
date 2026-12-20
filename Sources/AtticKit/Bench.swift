import AtticCore
import Foundation

/// `Attic --bench [photos]`: how long the slow parts take on this Mac, on a
/// made-up library (768-number prints, bursts of three to five retakes, 3%
/// copies). No real photos. The README's speed numbers come from here.
@MainActor
public enum Bench {
    public static func run(photos n: Int) throws {
        let all = library(n)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("attic-bench-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        print("\(n) made-up photos")

        let shot = try Demo.sample()
        let looks = 40
        time("look at one photo (Apple Vision, six at a time)", per: looks) {
            let q = OperationQueue(); q.maxConcurrentOperationCount = 6
            for _ in 0..<looks { q.addOperation { _ = try? Analyzer.features(of: shot) } }
            q.waitUntilAllOperationsAreFinished()
        }

        let cache = tmp.appendingPathComponent("features.json")
        let writer = Analyzer(cacheURL: cache)
        writer.fill(all)
        time("save what it learned") { writer.save() }
        let size = (try? FileManager.default.attributesOfItem(atPath: cache.path)[.size] as? Int) ?? 0
        print("  \(size / 1_000_000) MB on disk")
        let reader = Analyzer(cacheURL: cache)
        time("read it back at launch") { reader.load() }

        var lib = Library()
        time("find every look-alike") { lib = Library(all) }
        let store = StateStore(url: tmp.appendingPathComponent("state.json"))
        // Half the library already decided on, as after a long clean-up.
        try store.update { s in for p in all.prefix(n / 2) { s.decisions[p.id] = Decision(.keep, .confirm) } }
        var groups = Grouping.Result()
        time("group and pick keepers") { groups = Grouping.build(lib, state: store.state) }
        time("build the events") { _ = Events.build(all, groups: groups, state: store.state) }
        let id = groups.retakes.first?.photos.first?.id ?? all[n - 1].id
        time("one decision, saved and redrawn") {
            try? store.update { $0.decisions[id] = Decision(.delete, .confirm) }
            let g = Grouping.build(lib, state: store.state)
            _ = Events.build(all, groups: g, state: store.state)
        }
    }

    static func time(_ what: String, per n: Int = 1, _ f: () -> Void) {
        let t = ContinuousClock().measure(f)
        let s = (Double(t.components.seconds) + Double(t.components.attoseconds) / 1e18) / Double(n)
        print("  \(what): " + (s < 1 ? String(format: "%.0f ms", s * 1000) : String(format: "%.1f s", s)))
    }

    static func library(_ n: Int) -> [Photo] {
        var rng = SplitMix(seed: 7)
        func direction() -> [Float] { (0..<768).map { _ in Float(rng.unit() + rng.unit() + rng.unit() - 1.5) } }
        var out: [Photo] = []
        var when = Fixture.t0.addingTimeInterval(-Double(n) * 1800)
        while out.count < n {
            let scene = Similarity.normalised(direction())
            let burst = rng.unit() < 0.2 ? 3 + Int(rng.unit() * 3) : 1
            let hash = rng.next()
            when += rng.unit() < 0.1 ? 86400 * 2 * rng.unit() : 1800 * rng.unit()
            for k in 0..<burst where out.count < n {
                let off = Similarity.normalised(direction())
                let print = zip(scene, off).map { $0 + 0.2 * $1 }
                let copy = burst == 1 && rng.unit() < 0.03
                for c in 0..<(copy ? 2 : 1) where out.count < n {
                    out.append(Photo(
                        asset: Asset(id: "BENCH\(out.count)/L0/001", date: when + Double(k) * 20 + Double(c) * 86400 * 90,
                                     width: c == 0 ? 4032 : 1600, height: c == 0 ? 3024 : 1200,
                                     latitude: 48.8 + rng.unit(), longitude: 2.3 + rng.unit()),
                        features: Features(print: print, dhash: hash ^ UInt64(k) << 8, faces: 1, faceMin: rng.unit(),
                                           faceMean: rng.unit(), aesthetic: rng.unit(), sharpness: rng.unit() * 200,
                                           clipped: rng.unit() * 0.05, labels: ["beach": rng.unit()])))
                }
            }
        }
        return out
    }
}
