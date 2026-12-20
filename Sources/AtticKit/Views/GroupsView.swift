import AtticCore
import SwiftUI

/// Duplicates and Retakes: one strip per group, keeper suggested, and one
/// answer to give: "Looks right". The photos are the control: framed stays,
/// faded goes, a click switches it. "Delete" is said in one place only, where
/// photos really are deleted (chosen by the owner, 2026-12-20).
/// Keys: j/k or ↓/↑ group, ←/→ photo, space switch it, z look closer,
/// return looks right, a keep all, ⌘Z undo.
struct GroupsView: View {
    let kind: PhotoGroup.Kind
    @Bindable var model: AppModel
    @State private var current = 0
    @State private var shot = 0
    @State private var zoom: Zoom?
    @FocusState private var focused: Bool

    var groups: [PhotoGroup] { model.visibleGroups(kind) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                GroupsContent(kind: kind, model: model, current: current, shot: shot, zoom: $zoom, lazy: true,
                              select: { current = $0; shot = 0 })
            }
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            // Deferred: on a section switch the new list isn't in the window yet
            // when onAppear runs, and focus fell back to the window (keys went nowhere).
            .onAppear { DispatchQueue.main.async { focused = true } }
            .onKeyPress(characters: .init(charactersIn: "jkaz "), phases: .down) { press in
                key(press.characters, proxy: proxy)
            }
            .onKeyPress(keys: [.downArrow, .upArrow, .leftArrow, .rightArrow, .return]) { press in
                switch press.key {
                case .downArrow: return key("j", proxy: proxy)
                case .upArrow: return key("k", proxy: proxy)
                case .leftArrow: shot = max(0, shot - 1); return .handled
                case .rightArrow: shot = min((current(of: groups)?.photos.count ?? 1) - 1, shot + 1); return .handled
                default: if let g = current(of: groups) { model.confirm(g) }; return .handled
                }
            }
        }
        .background(Theme.bg)
        .sheet(item: $zoom, onDismiss: { focused = true }) { z in
            if let g = groups.first(where: { $0.id == z.group }) {
                ZoomView(group: g, index: z.index, model: model)
            }
        }
    }

    func current(of gs: [PhotoGroup]) -> PhotoGroup? { gs.indices.contains(current) ? gs[current] : nil }

    func key(_ c: String, proxy: ScrollViewProxy) -> KeyPress.Result {
        let gs = groups
        guard let g = current(of: gs) else { return .ignored }
        switch c {
        case "j": current = min(current + 1, gs.count - 1); shot = 0
        case "k": current = max(current - 1, 0); shot = 0
        case " ": if g.photos.indices.contains(shot) { model.toggle(g, g.photos[shot].id) }
        case "z": zoom = Zoom(group: g.id, index: min(shot, g.photos.count - 1)); return .handled
        case "a": model.keepAll(g)
        default: return .ignored
        }
        current = min(current, max(model.visibleGroups(kind).count - 1, 0))
        if let target = current(of: model.visibleGroups(kind)) { withAnimation(.snappy) { proxy.scrollTo(target.id, anchor: .center) } }
        return .handled
    }
}

struct Zoom: Identifiable { let group: String; let index: Int; var id: String { "\(group)#\(index)" } }

/// The list itself, without scrolling or keys: the window wraps it in a
/// ScrollView, the snapshot renderer draws it whole.
struct GroupsContent: View {
    let kind: PhotoGroup.Kind
    @Bindable var model: AppModel
    var current = 0
    var shot = 0
    @Binding var zoom: Zoom?
    var lazy = false
    var select: (Int) -> Void = { _ in }

    init(kind: PhotoGroup.Kind, model: AppModel, current: Int = 0, shot: Int = 0,
         zoom: Binding<Zoom?> = .constant(nil), lazy: Bool = false, select: @escaping (Int) -> Void = { _ in }) {
        self.kind = kind; self.model = model; self.current = current; self.shot = shot
        _zoom = zoom; self.lazy = lazy; self.select = select
    }

    var groups: [PhotoGroup] { model.visibleGroups(kind) }

    var body: some View {
        Group {
            if lazy { LazyVStack(alignment: .leading, spacing: 34) { rows } } else { VStack(alignment: .leading, spacing: 34) { rows } }
        }
        .padding(.horizontal, 30).padding(.bottom, 60)
    }

    @ViewBuilder var rows: some View {
        header
        if groups.isEmpty { done }
        ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
            GroupCard(group: g, model: model, focusedShot: i == current ? shot : nil, zoom: $zoom)
                .id(g.id)
                .onTapGesture { select(i) }
        }
    }

    var done: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(kind == .duplicates ? "No duplicates left to review." : "No retakes left to review.")
                .font(Theme.second).foregroundStyle(Theme.muted)
            if !model.marked.isEmpty {
                Button("See the \(model.marked.count.formatted()) ready to delete") { model.section = .marked }
                    .buttonStyle(ActionButton(kind: .primary))
            }
        }
        .padding(.vertical, 20)
    }

    var header: some View {
        let clear = model.clear(kind)
        let n = clear.reduce(0) { $0 + $1.photos.count - model.keepSet($1).count }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(kind == .duplicates ? "Duplicates" : "Retakes").font(Theme.title).foregroundStyle(Theme.ink)
                    if !groups.isEmpty {
                        Text("\(plural(groups.count, "group")) left").font(Theme.second).foregroundStyle(Theme.muted).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
                if !groups.isEmpty { Shortcuts() }
                if clear.count > 1 {
                    Button(clear.count == groups.count ? "All look right" : "\(clear.count.formatted()) clear ones look right") { model.confirmAll(kind) }
                        .buttonStyle(ActionButton())
                        .help("\(plural(n, "faded photo")) will wait in Ready to delete. Nothing is deleted yet, and ⌘Z brings them back.")
                }
            }
            if !groups.isEmpty {
                Text("Framed photos stay, faded ones go. Click a photo to change it.").font(Theme.second).foregroundStyle(Theme.muted)
            }
        }
        .padding(.top, 14)
    }
}

/// The keys, one click away instead of a line of them on every page.
struct Shortcuts: View {
    @State private var open = false

    let keys = [("↑ ↓", "Move between groups"), ("← →", "Move between photos"), ("space", "Keep it, or let it go"), ("z", "Look closer"),
                ("return", "Looks right"), ("a", "Keep all"), ("⌘Z", "Undo")]

    var body: some View {
        Button { open.toggle() } label: { Image(systemName: "keyboard").font(.system(size: 16)) }
            .buttonStyle(.plain).foregroundStyle(Theme.muted)
            .accessibilityLabel("Keyboard shortcuts").help("Keyboard shortcuts")
            .popover(isPresented: $open, arrowEdge: .bottom) {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                    ForEach(keys, id: \.0) { k, what in
                        GridRow {
                            Text(k).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
                            Text(what).font(Theme.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
                .padding(18)
            }
    }
}

struct GroupCard: View {
    let group: PhotoGroup
    @Bindable var model: AppModel
    let focusedShot: Int?
    @Binding var zoom: Zoom?

    static let when: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "d MMMM yyyy"; return f
    }()

    var span: String {
        let s = group.timeSpan
        if s < 60 { return "" }
        if s < 3600 { return ", \(Int((s / 60).rounded())) min apart" }
        if s < 86400 * 2 { return ", \(Int((s / 3600).rounded())) h apart" }
        let days = Int((s / 86400).rounded())
        if days < 60 { return ", \(plural(days, "day")) apart" }
        if days < 345 { return ", \(plural(days / 30, "month")) apart" }
        return ", \(plural(Int((Double(days) / 365).rounded()), "year")) apart"
    }

    /// Why this one, until you choose differently.
    func title(_ keep: Set<String>) -> String {
        keep == model.suggestedKeep(group) ? group.reason
            : keep.count == group.photos.count ? "Keeping all \(keep.count)"
            : keep.isEmpty ? "Keeping none" : "Keeping \(keep.count) of \(group.photos.count)"
    }

    var body: some View {
        let keep = model.keepSet(group)
        let n = group.photos.count, del = n - keep.count
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title(keep)).font(Theme.item).foregroundStyle(Theme.ink)
                    Text((group.kind == .duplicates ? plural(n, "copy", "copies") : plural(n, "shot")) + ", "
                         + Self.when.string(from: group.photos[0].asset.date) + span
                         + (group.kind == .retakes && group.datesDisagree ? ". Check these: they look alike, but the dates are far apart" : ""))
                        .font(Theme.caption).foregroundStyle(Theme.muted).monospacedDigit()
                }
                Spacer(minLength: 8)
                if del > 0 { Button("Keep all") { model.keepAll(group) }.buttonStyle(ActionButton()) }
                // Letting go of every copy is the one answer worth a second look.
                Button(del == n ? "Let all \(n) go" : "Looks right") { model.confirm(group) }
                    .buttonStyle(ActionButton(kind: del == n ? .danger : .primary))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148, maximum: 210), spacing: 16, alignment: .top)], alignment: .leading, spacing: 18) {
                ForEach(Array(group.photos.enumerated()), id: \.element.id) { i, p in
                    tile(p, i, keep.contains(p.id))
                }
            }
        }
        .contentShape(Rectangle())
    }

    func tile(_ p: Photo, _ i: Int, _ k: Bool) -> some View {
        let note = group.reviewed.contains(p.id) ? "Kept before" : k ? "Keeping"
            : group.flaws[p.id].map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Letting go"
        return VStack(alignment: .leading, spacing: 8) {
            Button { model.toggle(group, p.id) } label: {
                Thumb(id: p.id)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
                    .modifier(Lit(on: k))
                    .overlay(alignment: .bottomTrailing) { if k { KeepBadge().padding(8) } }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(k ? "Keeping photo \(i + 1). Let it go" : "Letting go of photo \(i + 1). Keep it")
            .help(k ? "Click to let this one go" : "Click to keep this one")
            HStack(spacing: 6) {
                Text(note).font(.system(size: 13, weight: k ? .semibold : .regular)).foregroundStyle(k ? Theme.keep : Theme.muted)
                    .lineLimit(1).padding(.vertical, 3)
                    .overlay(alignment: .bottom) { Rectangle().fill(focusedShot == i ? Theme.ink : .clear).frame(height: 2) }
                Spacer(minLength: 0)
                Button { zoom = Zoom(group: group.id, index: i) } label: {
                    Image(systemName: "magnifyingglass").font(.system(size: 13)).frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.muted)
                .accessibilityLabel("Look closer at photo \(i + 1)").help("Look closer")
            }
        }
    }
}

/// The tick on a photo that stays, so keeping isn't told by brightness alone.
struct KeepBadge: View {
    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.bg)
            .frame(width: 24, height: 24).background(Circle().fill(Theme.keep))
            .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 1.5).padding(-1.5))   // still seen on a white plate
    }
}

/// One photo, large, with its group an arrow key away: the place to check whose eyes are open.
struct ZoomView: View {
    let group: PhotoGroup
    @State var index: Int
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        let p = group.photos[min(index, group.photos.count - 1)]
        let k = model.keepSet(group).contains(p.id)
        VStack(spacing: 0) {
            Zoomed(id: p.id).frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
            HStack(spacing: 10) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(ActionButton()).disabled(index == 0).accessibilityLabel("Previous photo")
                Button { step(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(ActionButton()).disabled(index == group.photos.count - 1).accessibilityLabel("Next photo")
                Text("\(index + 1) of \(group.photos.count)").font(Theme.second).foregroundStyle(Theme.ink).monospacedDigit()
                Text(k ? "Keeping" : group.flaws[p.id] ?? "").font(Theme.second).foregroundStyle(Theme.muted)
                Spacer()
                Button(k ? "Let this one go" : "Keep this one") { model.toggle(group, p.id) }.buttonStyle(ActionButton())
                Button("Done") { dismiss() }.buttonStyle(ActionButton(kind: .primary)).keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.bottom, 18)
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 560, idealHeight: 700)
        .background(Theme.side)
        .focusable().focused($focused).focusEffectDisabled()
        .onAppear { DispatchQueue.main.async { focused = true } }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .space]) { press in
            switch press.key {
            case .leftArrow: step(-1)
            case .rightArrow: step(1)
            default: model.toggle(group, p.id)
            }
            return .handled
        }
        .onKeyPress(characters: .init(charactersIn: "z"), phases: .down) { _ in dismiss(); return .handled }
    }

    func step(_ d: Int) { index = min(max(index + d, 0), group.photos.count - 1) }
}
