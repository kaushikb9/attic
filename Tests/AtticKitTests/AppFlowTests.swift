import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import AtticCore
@testable import AtticKit

/// The app's flows, driven through AppModel exactly as the buttons drive it,
/// on the synthetic fixture library. No real photos, no Photos access.
@MainActor
struct Harness {
    let dir: URL
    let source: FolderSource
    let model: AppModel
    let best: URL

    init() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("attic-test-\(UUID().uuidString)")
        let lib = try Fixture.make(at: dir.appendingPathComponent("library"))
        source = FolderSource(dir: lib)
        best = dir.appendingPathComponent("best-of")
        model = AppModel(source: source, store: StateStore(url: dir.appendingPathComponent("home/state.json")),
                         analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: best),
                         summaryURL: dir.appendingPathComponent("home/last-run.json"))
        await model.start()
    }

    /// A second launch over the same state file.
    func relaunch() async -> AppModel {
        let m = AppModel(source: source, store: StateStore(url: dir.appendingPathComponent("home/state.json")),
                         analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: best))
        await m.start()
        return m
    }

    func files() -> [String] {
        (FileManager.default.enumerator(atPath: best.path)?.allObjects as? [String] ?? []).filter { $0.hasSuffix(".jpg") }.sorted()
    }
}

@MainActor @Suite struct ReviewFlows {
    @Test func theFixtureOpensWithOneDuplicateOneRetakeGroupAndABeachTrip() async throws {
        let h = try await Harness()
        #expect(h.model.phase == .ready)
        #expect(h.model.visibleGroups(.duplicates).count == 1)
        #expect(h.model.visibleGroups(.retakes).count == 1)
        #expect(h.model.visibleGroups(.retakes)[0].photos.count == 5)
        #expect(h.model.events.count == 1)
        #expect(h.model.events[0].autoName.hasPrefix("Beach · "))
    }

    @Test func theBlurredShotIsNotTheKeeperAndSaysWhy() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.retakes)[0]
        #expect(g.keeper != "RET3/L0/001")
        #expect(g.flaws["RET3/L0/001"]?.contains("face") == true)
    }

    @Test func confirmMarksTheRestAndTheGroupLeaves() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.retakes)[0]
        h.model.confirm(g)
        #expect(h.model.visibleGroups(.retakes).isEmpty)
        #expect(h.model.marked.count == 4)
        #expect(!h.model.marked.map(\.id).contains(g.keeper))
    }

    @Test func untickingEveryShotMarksTheWholeGroup() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.duplicates)[0]
        for p in g.photos where h.model.keepSet(g).contains(p.id) { h.model.toggle(g, p.id) }
        #expect(h.model.keepSet(g).isEmpty)
        h.model.confirm(g)
        #expect(h.model.marked.count == 2)
    }

    @Test func undoPutsTheGroupBack() async throws {
        let h = try await Harness()
        h.model.confirm(h.model.visibleGroups(.retakes)[0])
        #expect(h.model.canUndo)
        h.model.undo()
        #expect(h.model.visibleGroups(.retakes).count == 1)
        #expect(h.model.marked.isEmpty)
    }

    @Test func keepAllIsOneUndoAway() async throws {
        let h = try await Harness()
        h.model.keepAll(h.model.visibleGroups(.duplicates)[0])
        #expect(h.model.visibleGroups(.duplicates).isEmpty)
        #expect(h.model.message?.contains("⌘Z") == true)
        h.model.undo()
        #expect(h.model.visibleGroups(.duplicates).count == 1)
        #expect(h.model.message == nil)
    }

    @Test func aGroupLeavingTheViewSaysWhatHappened() async throws {
        let h = try await Harness()
        h.model.keepAll(h.model.visibleGroups(.duplicates)[0])
        #expect(h.model.message == "Kept all 2 · ⌘Z undoes")
        h.model.confirm(h.model.visibleGroups(.retakes)[0])
        #expect(h.model.message == "Letting go of 4 photos · ⌘Z undoes")
    }

    @Test func decisionsSurviveARelaunch() async throws {
        let h = try await Harness()
        h.model.keepAll(h.model.visibleGroups(.retakes)[0])
        let again = await h.relaunch()
        #expect(again.visibleGroups(.retakes).isEmpty)
        #expect(again.visibleGroups(.duplicates).count == 1)  // not answered, so still asked
    }

    /// "Not retakes" was a button until 0.1.4. Its decisions are in people's files.
    @Test func decisionsFromTheOldNotRetakesButtonStillCount() throws {
        let old = Data(#"{"verdict":"keep","source":"not_retakes","at":0}"#.utf8)
        #expect(try JSONDecoder().decode(Decision.self, from: old).verdict == .keep)
    }

    @Test func deleteSendsOneBatchAndThePhotosAreGone() async throws {
        let h = try await Harness()
        h.model.confirm(h.model.visibleGroups(.retakes)[0])
        h.model.confirm(h.model.visibleGroups(.duplicates)[0])
        await h.model.deleteMarked()
        #expect(h.source.deleteCalls.count == 1)
        #expect(h.source.deleteCalls[0].count == 5)
        #expect(h.model.marked.isEmpty)
        #expect(h.model.message?.contains("Recently Deleted") == true)
        let again = await h.relaunch()
        #expect(again.photos.count == h.model.photos.count)
    }

    @Test func cancellingPhotosPromptDeletesNothingAndKeepsTheMarks() async throws {
        let h = try await Harness()
        h.model.confirm(h.model.visibleGroups(.retakes)[0])
        h.source.cancelNextDelete = true
        await h.model.deleteMarked()
        #expect(h.source.deleteCalls.isEmpty)
        #expect(h.model.marked.count == 4)
        #expect(h.model.message == nil)
    }

    @Test func keepThisOneTakesAPhotoOutOfReadyToDelete() async throws {
        let h = try await Harness()
        h.model.confirm(h.model.visibleGroups(.retakes)[0])
        h.model.unmark(h.model.marked[0].id)
        #expect(h.model.marked.count == 3)
    }

    @Test func aPhotoReadyToDeleteNamesTheOneKeptInstead() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.retakes)[0]
        h.model.confirm(g)
        #expect(Set(h.model.instead.keys) == Set(h.model.marked.map(\.id)))
        #expect(h.model.instead.values.allSatisfy { $0.id == g.keeper })
        h.model.undo()
        #expect(h.model.instead.isEmpty)
    }

    @Test func aGroupLetGoWholeHasNothingKeptInstead() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.duplicates)[0]
        for p in g.photos where h.model.keepSet(g).contains(p.id) { h.model.toggle(g, p.id) }
        h.model.confirm(g)
        #expect(h.model.marked.count == 2 && h.model.instead.isEmpty)
    }

    @Test func theSummaryForAgentsHoldsCountsOnly() async throws {
        let h = try await Harness()
        let data = try Data(contentsOf: h.dir.appendingPathComponent("home/last-run.json"))
        let s = try JSONDecoder().decode([String: Int].self, from: data)
        #expect(s["photos"] == Fixture.specs.count)
        #expect(s["duplicate_groups"] == 1 && s["retake_groups"] == 1)
    }
}

@MainActor @Suite struct MarkAll {
    /// The demo library: 3 duplicate groups, 4 retake groups.
    func demo() async throws -> AppModel {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("attic-test-\(UUID().uuidString)")
        let m = AppModel(source: FolderSource(dir: try Demo.make(at: dir)), store: StateStore(url: dir.appendingPathComponent("state.json")),
                         analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: dir.appendingPathComponent("best-of")))
        await m.start()
        return m
    }

    @Test func takesEverySuggestionAndOneUndoBringsThemAllBack() async throws {
        let m = try await demo()
        #expect(m.visibleGroups(.retakes).count == 4)
        m.confirmAll(.retakes)
        #expect(m.visibleGroups(.retakes).isEmpty)
        #expect(m.marked.count == 11)
        #expect(m.visibleGroups(.duplicates).count == 3)  // only the section you are in
        m.undo()
        #expect(m.visibleGroups(.retakes).count == 4)
        #expect(m.marked.isEmpty)
    }

    @Test func followsYourOwnChangesAndSkipsGroupsYouAreKeepingWhole() async throws {
        let m = try await demo()
        let g = m.visibleGroups(.retakes)[0], other = g.photos.first { $0.id != g.keeper }!
        m.toggle(g, other.id)
        for p in m.visibleGroups(.retakes)[1].photos where p.id != m.visibleGroups(.retakes)[1].keeper { m.toggle(m.visibleGroups(.retakes)[1], p.id) }
        #expect(m.clear(.retakes).count == 3)
        m.confirmAll(.retakes)
        #expect(!m.marked.contains { $0.id == other.id })
        #expect(m.visibleGroups(.retakes).count == 1)
    }

    @Test func leavesLookAlikesFromDifferentDaysForYou() async throws {
        let h = try await Harness()
        let g = h.model.visibleGroups(.retakes)[0]
        #expect(h.model.clear(.retakes).contains { $0.id == g.id } == !g.datesDisagree)
    }
}

@MainActor @Suite struct FirstLaunch {
    @Test func theWelcomePageComesBeforeMacOSAsksForYourPhotos() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("attic-test-\(UUID().uuidString)")
        let source = FolderSource(dir: try Fixture.make(at: dir)); source.asked = false
        let m = AppModel(source: source, store: StateStore(url: dir.appendingPathComponent("state.json")),
                         analyzer: Analyzer(cacheURL: nil), exporter: Exporter(root: dir))
        await m.start()
        #expect(m.phase == .welcome)
        #expect(m.photos.isEmpty)
        await m.begin()
        #expect(m.phase == .ready)
    }

    @Test func theDemoNeverTouchesYourLibraryOrDecisions() async throws {
        let h = try await Harness()
        let s = Session(h.model)
        s.tryDemo()
        #expect(s.isDemo)
        await s.model.start()
        s.model.confirmAll(.retakes)
        await s.model.deleteMarked()
        #expect(h.source.deleteCalls.isEmpty)
        #expect(h.model.state.decisions.isEmpty)
    }
}

@Suite struct Look {
    /// WCAG contrast, 1 to 21.
    func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func lum(_ c: UInt32) -> Double {
            let v = [16, 8, 0].map { (s: Int) -> Double in
                let x = Double((c >> UInt32(s)) & 0xFF) / 255
                return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]
        }
        let (x, y) = (lum(a), lum(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test func everyTextColourReadsOnEverySurfaceInBothLooks() {
        let on: [(String, Theme.Pair, [Theme.Pair])] = [
            ("ink", Theme.inkHex, [Theme.bgHex, Theme.sideHex, Theme.pickHex, Theme.cardHex, Theme.softHex]),
            ("muted", Theme.mutedHex, [Theme.bgHex, Theme.sideHex, Theme.softHex]),
            ("keep", Theme.keepHex, [Theme.bgHex]),
            ("accent", Theme.accentHex, [Theme.bgHex, Theme.sideHex, Theme.pickHex]),
            ("delete", Theme.delHex, [Theme.bgHex]),
            ("on accent", Theme.onAccentHex, [Theme.accentHex]),
            ("on danger", Theme.bgHex, [Theme.delHex]),
        ]
        for (name, text, surfaces) in on {
            for s in surfaces {
                #expect(contrast(text.0, s.0) >= 4.5, "\(name), light")
                #expect(contrast(text.1, s.1) >= 4.5, "\(name), dark")
            }
        }
    }
}

@MainActor @Suite struct BestOfFlows {
    @Test func exportWritesOnlyTheTickedPhotosKeepingGPSButNotTheCamera() async throws {
        let h = try await Harness()
        let e = h.model.events[0]
        await h.model.export(e)
        #expect(h.model.message?.hasPrefix("Exported 3 photos to best-of") == true)
        let files = h.files()
        #expect(files.count == 3)
        for f in files {
            let url = h.best.appendingPathComponent(f)
            let src = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let props = try #require(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any])
            let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
            #expect(gps[kCGImagePropertyGPSLatitude] != nil && gps[kCGImagePropertyGPSLongitude] != nil, "\(f) lost its GPS")
            let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            #expect(tiff[kCGImagePropertyTIFFMake] == nil && tiff[kCGImagePropertyTIFFModel] == nil, "\(f) kept camera")
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
            #expect(exif[kCGImagePropertyExifDateTimeOriginal] != nil)
            #expect(exif[kCGImagePropertyExifLensModel] == nil && exif[kCGImagePropertyExifBodySerialNumber] == nil)
            let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0, hgt = props[kCGImagePropertyPixelHeight] as? Int ?? 0
            #expect(max(w, hgt) <= 2400 && max(w, hgt) > 0)
        }
        #expect(h.model.status(e) == .exported)
        #expect(FileManager.default.fileExists(atPath: h.best.appendingPathComponent("manifest.json").path))
    }

    @Test func theManifestNamesEventsAndLeavesCoordinatesToTheFiles() async throws {
        let h = try await Harness()
        await h.model.export(h.model.events[0])
        let m = try String(contentsOf: h.best.appendingPathComponent("manifest.json"), encoding: .utf8)
        #expect(m.contains("Beach"))
        for word in ["latitude", "longitude", "gps", "7.26", "43.7"] { #expect(!m.lowercased().contains(word)) }
    }

    @Test func exportingAgainAddsNoDuplicatesAndUntickedPhotosLeave() async throws {
        let h = try await Harness()
        let e = h.model.events[0]
        await h.model.export(e)
        await h.model.export(e)
        #expect(h.files().count == 3)
        h.model.togglePick(e, e.suggested[0])
        await h.model.export(e)
        #expect(h.files().count == 2)
    }

    @Test func renamingAnExportedEventMovesItsFolder() async throws {
        let h = try await Harness()
        let e = h.model.events[0]
        await h.model.export(e)
        await h.model.rename(e, to: "Beach week with friends")
        #expect(Set(h.files().map { String($0.split(separator: "/")[0]) }) == ["2026-04-beach-week-with-friends"])
        #expect(h.model.name(e) == "Beach week with friends")
    }

    @Test func anEventNeedsATickedPhotoToExport() async throws {
        let h = try await Harness()
        let e = h.model.events[0]
        for id in h.model.picked(e) { h.model.togglePick(e, id) }
        await h.model.export(e)
        #expect(h.files().isEmpty)
        #expect(h.model.message?.contains("Tick at least one") == true)
    }

    @Test func skipAndReopen() async throws {
        let h = try await Harness()
        let e = h.model.events[0]
        h.model.skipEvent(e)
        #expect(h.model.visibleEvents(.skipped).count == 1)
        h.model.reopenEvent(e)
        #expect(h.model.visibleEvents(.todo).count == 1)
    }
}

@Suite struct OnDeviceAnalysis {
    @Test func visionRunsOnAPictureAndBlurLowersSharpness() throws {
        let sharp = Fixture.draw(scene: 7, shift: 0, w: 600, h: 450, blur: false)
        let blurred = Fixture.draw(scene: 7, shift: 0, w: 600, h: 450, blur: true)
        let a = try Analyzer.features(of: sharp), b = try Analyzer.features(of: blurred)
        #expect(a.print.count > 100)
        #expect(abs(a.print.reduce(0) { $0 + $1 * $1 } - 1) < 0.01)  // unit length
        #expect(a.sharpness > b.sharpness * 2)
        #expect(a.aesthetic != nil)
    }

    @Test func theSamePictureHasTheSameHashAndPrint() throws {
        let img = Fixture.draw(scene: 3, shift: 0, w: 400, h: 300, blur: false)
        let a = try Analyzer.features(of: img), b = try Analyzer.features(of: img)
        #expect(a.dhash == b.dhash)
        #expect(Similarity.distance(a.print, b.print) < 0.01)
    }

}
