// End-to-end walks: Attic opens in the background on the demo library and is
// used through the accessibility API, the way VoiceOver uses it: buttons
// pressed, sidebar rows selected, menu items chosen, text read back. It never
// moves the mouse or takes the keyboard; keyboard shortcuts go through the
// app's own event queue (ATTIC_SCRIPT type:). Each walk starts fresh.
//   scripts/walks.sh [walk name...]          run them (all, in three parallel lanes)
//   scripts/walks.sh --gif <folder>          record the README GIFs
// Needs Accessibility permission for the terminal; without it, says so and
// exits 0 (skipped, not passed). "Name places with Apple Maps" is never
// pressed: it would send the demo's locations to Apple.
import AppKit
import ApplicationServices

guard AXIsProcessTrusted() else { print("e2e: skipped (no Accessibility permission for this terminal)"); exit(0) }
let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: walks <Attic.app> [walk...] | --gif [folder]"); exit(2) }
appURL = URL(fileURLWithPath: args[1])
try makeDemo()
if args.count > 2, args[2] == "--gif" {  // [--gif <folder> [look]]: record the README's GIFs instead
    let out = URL(fileURLWithPath: args.count > 3 ? args[3] : "docs/demo")
    do { try record(to: out, looks: args.count > 4 ? [args[4]] : ["light", "dark"]); try? fm.removeItem(at: root); exit(0) } catch { print("gif: \(error)"); exit(1) }
}
let only = Set(args.dropFirst(2))

// The walks. The demo library has 3 duplicate groups (each re-saved small),
// 4 retake groups (newest first: 5 terrier, 3 pasta, 4 puppy, 3 lake; 11 to
// let go) and 3 events to do.
let walks: [(String, (Walk) throws -> Void)] = [
    ("welcome", { w in
        try w.expect("Your photos never leave this Mac")
        try w.press("Try it on demo photos")
        try w.expect("4 groups left", within: 15)   // the demo opens on Retakes
        try w.expect("Nothing here is yours.")
        try w.press("All look right"); try w.expectCount("Ready to delete", 11)
        try w.press("Use my photos")                      // back to the library, with none of the demo's marks
        try w.expect("3 groups left", within: 15); try w.expectCount("Ready to delete", nil)
        try w.expect("Only on this Mac")
    }),
    ("first-launch", { w in
        try w.expect("3 groups left")
        try w.expectCount("Duplicates", 3); try w.expectCount("Retakes", 4); try w.expectCount("Best of", 3)
        try w.expectCount("Ready to delete", nil)
        try w.expect("The full-size original"); try w.expect("A smaller copy")
        try w.expect("Only on this Mac"); try w.expect("47 photos")
    }),
    ("duplicates-by-clicks", { w in
        try w.press("Letting go of photo 2. Keep it")   // keep both: the title says so
        try w.expect("Keeping all 2")
        try w.press("Keeping photo 2. Let it go")
        try w.press("Looks right")
        try w.expect("Letting go of 1 photo · ⌘Z undoes")
        try w.expect("2 groups left"); try w.expectCount("Ready to delete", 1)
        try w.menu("Edit", "Undo")
        try w.expect("3 groups left"); try w.expectCount("Ready to delete", nil)
        try w.press("Keep all")
        try w.expect("Kept all 2 · ⌘Z undoes")
        try w.menu("Edit", "Undo")
        try w.expectCount("Duplicates", 3)
        try w.press("Keep all"); try w.press("Dismiss")
        try w.reject("Kept all 2")
    }),
    ("all-look-right", { w in
        try w.press("All look right")
        try w.expect("Letting go of 3 photos from 3 groups · ⌘Z undoes"); try w.expectCount("Ready to delete", 3)
        try w.expect("No duplicates left to review.")
        try w.menu("Edit", "Undo")                        // one undo brings every group back
        try w.expectCount("Duplicates", 3); try w.expectCount("Ready to delete", nil)
        try w.press("All look right")
        try w.press("See the 3 ready to delete")
        try w.expect("Delete 3 from Photos…")
    }),
    ("look-closer", { w in
        try w.sidebar("Retakes")
        try w.expect("4 groups left")   // Duplicates has a "photo 2" as well
        try w.press("Look closer at photo 2")
        try w.expect("2 of 5"); try w.expect("weaker framing")
        try w.press("Keep this one"); try w.expect("Let this one go")
        try w.press("Next photo"); try w.expect("3 of 5")
        try w.press("Done")
        try w.reject("3 of 5"); try w.expect("Keeping 2 of 5")
        try w.press("Keyboard shortcuts"); try w.expectAnywhere("Move between groups")
    }),
    ("keyboard", { w in
        // j moves to the pasta, a keeps all of it, then the puppy is current:
        // space turns its first photo back to keep, return says the rest is right.
        // The keys fire on their own schedule, so only the end state is checked.
        try w.expect("Letting go of 2 photos · ⌘Z undoes", within: 8)
        try w.expectCount("Retakes", 2); try w.expectCount("Ready to delete", 2)
        try w.reject("4 shots")
    }),
    ("same-spot", { w in
        // Four clicks where the first "Looks right" was answer four groups:
        // nothing on the page may move out from under the pointer.
        try w.expect("No retakes left to review.", within: 8)
        try w.expectCount("Ready to delete", 11)
    }),
    ("retakes-delete", { w in
        try w.sidebar("Retakes")
        try w.expect("4 groups left")
        try w.press("Keep all")
        try w.expect("Kept all 5 · ⌘Z undoes")
        try w.menu("Edit", "Undo")
        try w.press("Looks right")
        try w.expect("Letting go of 4 photos"); try w.expectCount("Ready to delete", 4)
        try w.sidebar("Ready to delete")
        try w.expect("Delete 4 from Photos…")
        try w.press("Keep this one")
        try w.expect("Kept 1 · ⌘Z undoes"); try w.expect("Delete 3 from Photos…")
        try w.press("Delete 3 from Photos…")
        try w.expect("Deleted 3 photos. They stay in Recently Deleted in Photos for 30 days.")
        try w.expect("Nothing here yet.")
        let gone = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: w.library.appendingPathComponent("deleted.json")))) ?? []
        try check(gone.count == 3, "the library recorded \(gone.count) deletions, expected 3")
    }),
    ("best-of-export-rename-skip", { w in
        try w.sidebar("Best of")
        try w.expect("3 events to do · 0 exported · 0 photos in")
        try w.press("Photo 1, picked")
        try w.expect("Export 2 to best-of")
        try w.press("Export 2 to best-of")
        try w.expect("Exported 2 photos to best-of."); try w.expect("1 exported · 2 photos in best-of")
        try w.sidebar("Retakes"); try w.sidebar("Best of")   // the exported event leaves To do
        try w.expect("2 events to do")
        let folders = try fm.contentsOfDirectory(atPath: w.best.path).filter { !$0.hasPrefix(".") && $0 != "manifest.json" }
        let jpgs = try folders.flatMap { try fm.contentsOfDirectory(atPath: w.best.appendingPathComponent($0).path) }.filter { $0.hasSuffix(".jpg") }
        try check(folders.count == 1 && jpgs.count == 2, "export wrote \(folders.count) folders and \(jpgs.count) photos, expected 1 and 2")
        try check(fm.fileExists(atPath: w.best.appendingPathComponent("manifest.json").path), "no manifest.json")
        try w.press("Exported"); try w.element("Show in Finder"); try w.press("To do")
        try w.press("Rename")
        try w.enter("E2E weekend")
        try w.expect("E2E weekend")
        try w.press("Skip event")
        try w.expect("1 event to do")
        try w.press("Skipped")
        try w.press("Reopen")
        try w.press("To do")
        try w.expect("2 events to do")
    }),
    ("menus-and-rescan", { w in
        try w.menu("Go", "Retakes"); try w.expect("4 groups left")
        try w.menu("Go", "Best of"); try w.expect("events to do")
        try w.menu("Go", "Ready to delete"); try w.expect("Nothing here yet.")
        try w.menu("Go", "Duplicates")
        try w.press("Keep all")
        try w.menu("File", "Rescan Library")
        try w.expect("2 groups left"); try w.expectCount("Retakes", 4)   // decisions survive a rescan
    }),
]

let scripts = ["keyboard": "section:retakes,type:j,type:a,type: ,type:\r",
               "same-spot": "size:1280x800,section:retakes,click:1198/177/4/350"]
let starts = ["welcome": "welcome"]
var failed = 0
for (name, body) in walks where only.isEmpty || only.contains(name) {
    let started = Date()
    do {
        let w = try Walk(script: scripts[name] ?? "", start: starts[name])
        defer { w.close() }
        try body(w)
        print("e2e: ✓ \(name) (\(String(format: "%.1f", Date().timeIntervalSince(started))) s)")
    } catch {
        failed += 1
        print("e2e: ✘ \(name): \(error)")
    }
}
try? fm.removeItem(at: root)
print(failed == 0 ? "e2e: all walks passed" : "e2e: \(failed) walk\(failed == 1 ? "" : "s") failed")
exit(failed == 0 ? 0 : 1)
