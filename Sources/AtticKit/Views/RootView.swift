import AppKit
import AtticCore
import SwiftUI

public struct RootView: View {
    let session: Session

    public init(session: Session) { self.session = session }

    public var body: some View {
        let model = session.model
        Group {
            switch model.phase {
            case .starting:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .welcome:
                WelcomeView(session: session)
            case .denied:
                AccessView(session: session)
            case let .analyzing(done, total):
                VStack(spacing: 14) {
                    Text("Looking at your photos").font(Theme.title).foregroundStyle(Theme.ink)
                    ProgressView(value: Double(done), total: Double(max(total, 1))).frame(width: 340).tint(Theme.accent)
                    Text("\(done.formatted()) of \(total.formatted()), on this Mac only")
                        .font(Theme.second).foregroundStyle(Theme.muted).monospacedDigit()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                NavigationSplitView {
                    Sidebar(session: session).navigationSplitViewColumnWidth(min: 210, ideal: 226)
                } detail: {
                    // The message floats over the page. As a bar above it, it
                    // pushed "Looks right" out from under the pointer after the
                    // first press, so the next ones hit nothing (2026-12-20).
                    SectionView(model: model)
                        .overlay(alignment: .bottom) {
                            if let m = model.message { Banner(text: m) { model.message = nil }.padding(.horizontal, 30).padding(.bottom, 18) }
                        }
                }
                .id(ObjectIdentifier(model))  // the demo and your library never share scroll or selection
            }
        }
        .background(Theme.bg)
        .environment(session.thumbs)
        .toolbar(removing: .title)
        .frame(minWidth: 960, minHeight: 620)
    }
}

/// Before macOS asks for your photos: what Attic does with them, and a way to
/// look around without saying yes.
struct WelcomeView: View {
    let session: Session

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 22) {
                Text("Clear out the copies. Keep the good ones.")
                    .font(.system(size: 38, weight: .bold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 14) {
                    promise("lock", "Your photos never leave this Mac", "No account and no AI service. macOS blocks Attic from the internet.")
                    promise("bolt", "Thousands of photos a minute", "Apple’s own photo analysis does the looking, on your Mac’s chip.")
                    promise("hand.raised", "Nothing is deleted behind your back", "You choose, Photos asks once more, and deleted photos can be restored for 30 days.")
                }
                HStack(spacing: 10) {
                    Button("Look through my photos") { Task { await session.useMyPhotos() } }
                        .buttonStyle(ActionButton(kind: .accent)).keyboardShortcut(.defaultAction)
                    Button("Try it on demo photos") { session.tryDemo() }.buttonStyle(ActionButton())
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: 440, alignment: .leading).padding(48)
            WelcomeArt().frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }

    func promise(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.second).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Five tries at one photo, one of them framed: the whole idea in a picture.
struct WelcomeArt: View {
    @State private var shots: [CGImage] = []

    var body: some View {
        ArtPile(shots: shots)
            .task { if shots.isEmpty { shots = await Task.detached { Demo.tries() }.value } }
    }
}

struct ArtPile: View {
    let shots: [CGImage]

    var body: some View {
        ZStack {
            Theme.side
            ForEach(Array(shots.enumerated()), id: \.offset) { i, img in
                let last = i == shots.count - 1
                Image(decorative: img, scale: 1).resizable().scaledToFill()
                    .frame(width: last ? 270 : 200, height: last ? 360 : 266)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
                    .modifier(Lit(on: last))
                    .shadow(color: .black.opacity(last ? 0.3 : 0.12), radius: last ? 26 : 10, y: last ? 14 : 5)
                    .rotationEffect(.degrees([-11, 9, -7, 12, 0][i]))
                    .offset(x: [-135, 140, 125, -120, 0][i], y: [-150, -165, 160, 170, 0][i])
            }
        }
        .accessibilityHidden(true)
    }
}

struct SectionView: View {
    @Bindable var model: AppModel
    var body: some View {
        switch model.section {
        case .duplicates: GroupsView(kind: .duplicates, model: model).id("dup")
        case .retakes: GroupsView(kind: .retakes, model: model).id("ret")
        case .bestOf: BestOfView(model: model)
        case .marked: MarkedView(model: model)
        }
    }
}

struct Sidebar: View {
    let session: Session
    var model: AppModel { session.model }

    func count(_ s: AppModel.Section) -> Int {
        switch s {
        case .duplicates: model.visibleGroups(.duplicates).count
        case .retakes: model.visibleGroups(.retakes).count
        case .bestOf: model.visibleEvents(.todo).count
        case .marked: model.marked.count
        }
    }

    // Buttons, not a List: macOS paints a List's selection bright blue when the
    // window is in front, and the row's own colours didn't follow (dark on blue,
    // 2026-12-20). Drawn here, it's the same in front or behind, and a click
    // leaves the keyboard with the photos.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                heading("Clean up")
                row(.duplicates, "square.on.square")
                row(.retakes, "square.stack.3d.down.right")
                heading("Curate").padding(.top, 14)
                row(.bestOf, "star")
                row(.marked, "trash").padding(.top, 18)
            }
            .padding(.horizontal, 10).padding(.top, 8)
        }
        .background(Theme.side)
        .safeAreaInset(edge: .bottom) { footer }
    }

    func heading(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
            .padding(.horizontal, 8).padding(.bottom, 3).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if session.isDemo {
                Text("These are demo photos. Nothing here is yours.").font(Theme.caption).foregroundStyle(Theme.muted)
                Button("Use my photos") { Task { await session.useMyPhotos() } }.buttonStyle(ActionButton(kind: .accent))
            } else {
                if model.unavailable > 0 {
                    Text("\(plural(model.unavailable, "photo")) only in iCloud, not looked at")
                        .font(Theme.caption).foregroundStyle(Theme.muted)
                }
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: "lock").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Only on this Mac").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
                        Text(scanned).font(Theme.caption).foregroundStyle(Theme.muted).monospacedDigit()
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.bottom, 16)
    }

    var scanned: String {
        let n = plural(model.photos.count, "photo")
        guard let s = model.scanSeconds else { return n }
        return s < 1 ? "\(n), under 1 s" : "\(n) in \(Int(s.rounded())) s"
    }

    func row(_ s: AppModel.Section, _ icon: String) -> some View {
        let n = count(s), on = model.section == s
        return Button { model.section = s } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 18)
                Text(s.title).foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
                if n > 0 { Text(n.formatted()).monospacedDigit().foregroundStyle(on ? Theme.ink : Theme.muted) }
            }
            .font(.system(size: 14))
            .padding(.horizontal, 8).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.pick : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s.title).accessibilityValue(n > 0 ? n.formatted() : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct MarkedView: View {
    @Bindable var model: AppModel
    var body: some View { ScrollView { MarkedContent(model: model) }.background(Theme.bg) }
}

struct MarkedContent: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                Text("Ready to delete").font(Theme.title).foregroundStyle(Theme.ink)
                Spacer()
                if !model.marked.isEmpty || model.working.contains("delete") {
                    Button(model.working.contains("delete") ? "Deleting…" : "Delete \(model.marked.count.formatted()) from Photos…") {
                        Task { await model.deleteMarked() }
                    }
                    .buttonStyle(ActionButton(kind: .danger))
                    .disabled(model.working.contains("delete"))
                }
            }
            .padding(.top, 16)
            if model.marked.isEmpty {
                Text("Nothing here yet. Answer some groups in Duplicates or Retakes, then delete the photos you let go in one go.")
                    .font(Theme.second).foregroundStyle(Theme.muted)
            } else {
                Text((model.instead.isEmpty ? "" : "Photos you let go, each with the one you're keeping instead in its corner. ")
                     + "Nothing is deleted until you press Delete. Photos asks once more, and keeps them in Recently Deleted for 30 days.")
                    .font(Theme.second).foregroundStyle(Theme.muted).frame(maxWidth: 720, alignment: .leading)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 190), spacing: 16, alignment: .top)], alignment: .leading, spacing: 22) {
                    ForEach(model.marked) { tile($0) }
                }
            }
        }
        .padding(.horizontal, 30).padding(.bottom, 60)
    }

    /// A photo on its way out: why, and what stays instead.
    func tile(_ p: Photo) -> some View {
        let kept = model.instead[p.id]
        let why = kept.map { Ranking.flaw(of: p, nextTo: $0) ?? "much the same" } ?? "you haven't kept one like it"
        return VStack(alignment: .leading, spacing: 4) {
            Thumb(id: p.id).clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if let kept {
                        Thumb(id: kept.id).frame(width: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.keep, lineWidth: 2).padding(-2))
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 1)   // seen on a white photo too
                            .padding(8)
                            .accessibilityLabel("Keeping this one instead").help("The one you're keeping instead")
                    }
                }
                .padding(.bottom, 4)
            Text(why.prefix(1).uppercased() + why.dropFirst()).font(Theme.caption).foregroundStyle(Theme.muted)
            Button("Keep this one") { model.unmark(p.id) }
                .buttonStyle(.plain).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent)
        }
    }
}

struct Banner: View {
    let text: String
    let close: () -> Void
    // No fixedSize and no Spacer: that pairing sent AppKit into a layout loop
    // ("layoutSubtreeIfNeeded on a view which is already being laid out") and
    // the whole window drew blank after a delete (2026-09-26).
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.ink)
            Button { close() } label: { Image(systemName: "xmark").frame(width: 22, height: 22).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Theme.muted).accessibilityLabel("Dismiss")
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.soft))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.line))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 6)
    }
}

struct AccessView: View {
    let session: Session
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 40)).foregroundStyle(Theme.muted)
            Text("Attic needs access to your photo library").font(Theme.title)
            Text("It looks at your photos on this Mac only. Turn on Attic under Privacy & Security › Photos, then reopen it.")
                .font(Theme.second).foregroundStyle(Theme.muted).multilineTextAlignment(.center).frame(maxWidth: 420)
            Button("Open Privacy Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
            }
            .buttonStyle(ActionButton(kind: .primary))
            Button("Try it on demo photos") { session.tryDemo() }.buttonStyle(ActionButton())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }
}

public struct AtticApp: App {
    @State private var session: Session
    private var model: AppModel { session.model }

    public init() {
        // macOS can remember "no windows" from an earlier run, and then Attic
        // launched with nothing on screen (2026-12-20). Always start fresh.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
        _session = State(initialValue: Session.live())
    }

    public var body: some Scene {
        // One window: two would share one set of decisions and one selection.
        Window("Attic", id: "main") {
            RootView(session: session)
                .task(id: ObjectIdentifier(model)) { await model.start(); await Script.run(model) }
        }
        .defaultSize(width: 1240, height: 820)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }.keyboardShortcut("z").disabled(!model.canUndo)
            }
            CommandGroup(after: .newItem) {
                Button("Rescan Library") { Task { await model.rescan() } }.keyboardShortcut("r")
            }
            CommandMenu("Go") {
                ForEach(Array(AppModel.Section.allCases.enumerated()), id: \.element) { i, s in
                    Button(s.title) { model.section = s }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
        }
    }
}
