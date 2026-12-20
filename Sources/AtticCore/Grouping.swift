import Foundation

public struct PhotoGroup: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable { case duplicates, retakes }
    public let id: String
    public let kind: Kind
    /// In the order they were taken.
    public let photos: [Photo]
    public let keeper: String
    public let reason: String
    public let flaws: [String: String]
    public let closeCall: Bool
    /// Ids already decided on in an earlier session ("kept before").
    public let reviewed: Set<String>
    public let timeSpan: TimeInterval
    public var datesDisagree: Bool { timeSpan > Grouping.Tuning().hourS }
}

/// The photos with every look-alike pair among them. Finding the pairs is the
/// slow part and doesn't depend on what you decide, so it runs once per scan
/// and each decision only filters it.
public struct Library: Sendable {
    public private(set) var photos: [Photo]
    private(set) var pairs: [(Int, Int, Float)]

    public init() { photos = []; pairs = [] }

    public init(_ photos: [Photo], tuning: Grouping.Tuning = .init()) {
        self.photos = photos
        pairs = Similarity.nearPairs(photos.map(\.features.print), limit: tuning.pairLimit)
    }

    public mutating func remove(_ ids: Set<String>) {
        var position = [Int](repeating: -1, count: photos.count)
        var kept: [Photo] = []
        for (i, p) in photos.enumerated() where !ids.contains(p.id) { position[i] = kept.count; kept.append(p) }
        pairs = pairs.compactMap { i, j, d in
            position[i] < 0 || position[j] < 0 ? nil : (position[i], position[j], d)
        }
        photos = kept
    }

    /// For each photo being let go, the most alike one being kept. When a
    /// photo has none of its own, it takes that of the let-go photo most like
    /// it: a group's far ends are only linked through its middle.
    public func kept(insteadOf going: Set<String>, keeping: Set<String>) -> [String: Photo] {
        guard !going.isEmpty else { return [:] }
        var best: [Int: (Int, Float)] = [:], links: [(Float, Int, Int)] = []
        for (i, j, d) in pairs {
            for (a, b) in [(i, j), (j, i)] where going.contains(photos[a].id) {
                if keeping.contains(photos[b].id) { if d < best[a]?.1 ?? .infinity { best[a] = (b, d) } }
                else if going.contains(photos[b].id) { links.append((d, a, b)) }
            }
        }
        links.sort { $0.0 < $1.0 }
        while let l = links.first(where: { best[$0.1] == nil && best[$0.2] != nil }) { best[l.1] = (best[l.2]!.0, l.0) }
        return Dictionary(uniqueKeysWithValues: best.map { (photos[$0.key].id, photos[$0.value.0]) })
    }
}

public enum Grouping {
    /// Set on a real ~650-photo library from the numbers, not by eye: under 0.45 was the same shot at any gap; 0.45
    /// to 0.55 was a retake only within minutes. Near-copies (<0.15 with a
    /// matching perceptual hash) were ~10 pairs; osxphotos found no byte-exact
    /// duplicates.
    public struct Tuning: Sendable {
        public var cut: Float = 0.45
        public var spread: Float = 0.72
        public var nearS: TimeInterval = 300
        public var nearBonus: Float = 0.10
        public var hourS: TimeInterval = 3600
        public var hourBonus: Float = 0.03
        public var dupDistance: Float = 0.15
        public var dupHamming = 5
        /// Nothing further apart than this can end up in a group.
        var pairLimit: Float { max(cut + nearBonus + 0.01, dupDistance) }
        public init() {}
    }

    public struct Result: Sendable {
        public var duplicates: [PhotoGroup] = []
        public var retakes: [PhotoGroup] = []
        /// Non-keepers of duplicate groups: the retake pass never sees them.
        public var duplicateLosers: Set<String> = []
        public init() {}
    }

    public static func build(_ all: [Photo], state: AtticState, tuning t: Tuning = Tuning()) -> Result {
        build(Library(all, tuning: t), state: state, tuning: t)
    }

    public static func build(_ library: Library, state: AtticState, tuning t: Tuning = Tuning()) -> Result {
        // Shots marked for deletion are out; the rest may still group.
        var photos: [Photo] = []
        var position = [Int](repeating: -1, count: library.photos.count)
        for (i, p) in library.photos.enumerated() where state.decisions[p.id]?.verdict != .delete {
            position[i] = photos.count
            photos.append(p)
        }
        let pairs = library.pairs.compactMap { i, j, d in
            position[i] < 0 || position[j] < 0 ? nil : (position[i], position[j], d)
        }
        var result = Result()

        // 1. Duplicates: near-identical pixels, at any time apart.
        var ds = DisjointSet(photos.count)
        for (i, j, d) in pairs where d <= t.dupDistance
            && Similarity.hamming(photos[i].features.dhash, photos[j].features.dhash) <= t.dupHamming {
            ds.union(i, j)
        }
        var dupOf = Set<Int>()
        for comp in ds.components() where comp.count > 1 {
            let members = comp.map { photos[$0] }
            guard let g = group(.duplicates, members, state) else { continue }
            result.duplicates.append(g)
            for i in comp where photos[i].id != g.keeper { dupOf.insert(i); result.duplicateLosers.insert(photos[i].id) }
        }

        // 2. Retakes among what is left. Time only nudges the distance:
        //    timestamps lie (WhatsApp, other phones, camera clocks).
        func adjusted(_ i: Int, _ j: Int, _ d: Float) -> Float {
            let dt = abs(photos[i].asset.date.timeIntervalSince(photos[j].asset.date))
            return d - (dt < t.nearS ? t.nearBonus : dt < t.hourS ? t.hourBonus : 0)
        }
        var near: [Int: [Int: Float]] = [:]
        var edges: [(Int, Int, Float)] = []
        for (i, j, d) in pairs where !dupOf.contains(i) && !dupOf.contains(j) {
            let a = adjusted(i, j, d)
            near[i, default: [:]][j] = a
            near[j, default: [:]][i] = a
            edges.append((i, j, a))
        }
        let clusters = Clustering.averageLinkage(n: photos.count, edges: edges, cut: t.cut, spread: t.spread) { i, j in
            near[i]?[j] ?? 2  // not a near pair: far apart
        }
        for c in clusters {
            if let g = group(.retakes, c.map { photos[$0] }, state) { result.retakes.append(g) }
        }
        result.duplicates.sort { $0.photos[0].asset.date > $1.photos[0].asset.date }
        result.retakes.sort { $0.photos[0].asset.date > $1.photos[0].asset.date }
        return result
    }

    /// Nil when every photo in it was already decided on.
    static func group(_ kind: PhotoGroup.Kind, _ members: [Photo], _ state: AtticState) -> PhotoGroup? {
        let reviewed = Set(members.map(\.id).filter { state.decisions[$0] != nil })
        guard reviewed.count < members.count else { return nil }
        let photos = members.sorted { $0.asset.date < $1.asset.date }
        let r: Ranking.Result
        var reason: String
        if kind == .duplicates {
            r = duplicateRank(photos)
            let k = photos.first { $0.id == r.keeper }!
            let smaller = photos.contains { $0.asset.pixels < k.asset.pixels * 0.9 }
            reason = smaller ? "The full-size original" : "The same picture \(photos.count) times"
        } else {
            r = Ranking.rank(photos)
            reason = r.reason
        }
        let dates = photos.map(\.asset.date)
        let id = kind.rawValue + ":" + (photos.map(\.id).min() ?? "")
        return PhotoGroup(id: id, kind: kind, photos: photos, keeper: r.keeper, reason: reason,
                          flaws: r.flaws, closeCall: kind == .retakes && r.closeCall, reviewed: reviewed,
                          timeSpan: dates.max()!.timeIntervalSince(dates.min()!))
    }

    /// Copies of one picture: keep the favourite, then the edited one, then the
    /// biggest, then the oldest (the original).
    static func duplicateRank(_ photos: [Photo]) -> Ranking.Result {
        let order = photos.sorted {
            let (a, b) = ($0.asset, $1.asset)
            if a.favorite != b.favorite { return a.favorite }
            if a.edited != b.edited { return a.edited }
            if abs(a.pixels - b.pixels) > 0.1 * max(a.pixels, b.pixels) { return a.pixels > b.pixels }
            return a.date < b.date
        }
        let keeper = order[0]
        var flaws: [String: String] = [:]
        for p in order.dropFirst() {
            flaws[p.id] = p.asset.pixels < keeper.asset.pixels * 0.9 ? "a smaller copy" : "a copy"
        }
        return Ranking.Result(order: order.map(\.id), scores: [:], reason: "", flaws: flaws, closeCall: false)
    }
}
