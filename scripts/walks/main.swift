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
if args.count > 2, args[2] == "--gif" {  // [--gif <folder>]: record the README's GIFs instead
    let out = URL(fileURLWithPath: args.count > 3 ? args[3] : "docs/demo")
    do { try record(to: out); try? fm.removeItem(at: root); exit(0) } catch { print("gif: \(error)"); exit(1) }
}
let only = Set(args.dropFirst(2))

// The walks. The demo library has 3 duplicate groups (each re-saved small),
// 4 retake groups (newest first: 5 friends, 3 lunch, 4 dog, 3 summit; 11 to
// let go) and 3 events to do.
let walks: [(String, (Walk) throws -> Void)] = [
    ("welcome", { w in
        try w.expect("Your photos never leave this Mac")
        try w.press("Try it on demo photos")
        try w.expect("4 groups, 11 photos you can let go", within: 15)   // the demo opens on Retakes
        try w.expect("Nothing here is yours.")
        try w.press("Mark all 11"); try w.expectCount("Marked for deletion", 11)
        try w.press("Use my photos")                      // back to the library, with none of the demo's marks
        try w.expect("3 groups, 3 photos you can let go", within: 15); try w.expectCount("Marked for deletion", nil)
        try w.expect("Only on this Mac")
    }),
    ("first-launch", { w in
        try w.expect("3 groups, 3 photos you can let go")
        try w.expectCount("Duplicates", 3); try w.expectCount("Retakes", 4); try w.expectCount("Best of", 3)
        try w.expectCount("Marked for deletion", nil)
        try w.expect("The full-size original"); try w.expect("a smaller copy")
        try w.expect("Only on this Mac"); try w.expect("47 photos")
    }),
    ("duplicates-by-clicks", { w in
        try w.press("Deleting shot 2. Switch to keep")   // keep both: the title says so
        try w.expect("Keeping all 2")
        try w.press("Keeping shot 2. Switch to delete")
        try w.press("Mark 1 for deletion")
        try w.expect("Marked 1 for deletion · ⌘Z undoes")
        try w.expect("2 groups, 2 photos"); try w.expectCount("Marked for deletion", 1)
        try w.menu("Edit", "Undo")
        try w.expect("3 groups, 3 photos"); try w.expectCount("Marked for deletion", nil)
        try w.press("Keep all")
        try w.expect("Kept all 2 · ⌘Z undoes")
        try w.menu("Edit", "Undo")
        try w.press("Skip")
        try w.expect("Skipped until next launch · ⌘Z undoes"); try w.expectCount("Duplicates", 2)
        try w.menu("Edit", "Undo")
        try w.expectCount("Duplicates", 3)
        try w.press("Keep all"); try w.press("Dismiss")
        try w.reject("Kept all 2")
    }),
    ("mark-all", { w in
        try w.press("Mark all 3")
        try w.expect("Marked 3 from 3 groups · ⌘Z undoes"); try w.expectCount("Marked for deletion", 3)
        try w.expect("No duplicates left to review.")
        try w.menu("Edit", "Undo")                        // one undo brings every group back
        try w.expectCount("Duplicates", 3); try w.expectCount("Marked for deletion", nil)
        try w.press("Mark all 3")
        try w.press("Review the 3 marked")
        try w.expect("Delete 3 from Photos…")
    }),
    ("look-closer", { w in
        try w.sidebar("Retakes")
        try w.expect("4 groups, 11 photos")   // Duplicates has a "shot 2" as well
        try w.press("Look closer at shot 2")
        try w.expect("2 of 5"); try w.expect("unclear faces")
        try w.press("Keep this one"); try w.expect("Delete this one")
        try w.press("Next shot"); try w.expect("3 of 5")
        try w.press("Done")
        try w.reject("3 of 5"); try w.expect("Keeping 2 of 5")
        try w.press("Keyboard shortcuts"); try w.expectAnywhere("Move between groups")
    }),
    ("keyboard", { w in
        // j moves to the lunch, a keeps all of it, then the dog is current:
        // space turns its first shot back to keep, return marks the rest.
        // The keys fire on their own schedule, so only the end state is checked.
        try w.expect("Marked 2 for deletion · ⌘Z undoes", within: 8)
        try w.expectCount("Retakes", 2); try w.expectCount("Marked for deletion", 2)
        try w.reject("4 shots")
    }),
    ("retakes-marked-delete", { w in
        try w.sidebar("Retakes")
        try w.expect("4 groups, 11 photos you can let go")
        try w.press("Not retakes")
        try w.expect("Kept all 5, not retakes · ⌘Z undoes")
        try w.menu("Edit", "Undo")
        try w.press("Mark 4 for deletion")
        try w.expect("Marked 4 for deletion"); try w.expectCount("Marked for deletion", 4)
        try w.sidebar("Marked for deletion")
        try w.expect("Delete 4 from Photos…")
        try w.press("Keep instead")
        try w.expect("Kept 1 · ⌘Z undoes"); try w.expect("Delete 3 from Photos…")
        try w.press("Delete 3 from Photos…")
        try w.expect("Deleted 3 photos. They stay in Recently Deleted in Photos for 30 days.")
        try w.expect("Nothing marked.")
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
        try w.menu("Go", "Retakes"); try w.expect("4 groups, 11 photos you can let go")
        try w.menu("Go", "Best of"); try w.expect("events to do")
        try w.menu("Go", "Marked for deletion"); try w.expect("Nothing marked.")
        try w.menu("Go", "Duplicates")
        try w.press("Keep all")
        try w.menu("File", "Rescan Library")
        try w.expect("2 groups, 2 photos"); try w.expectCount("Retakes", 4)   // decisions survive a rescan
    }),
]

let scripts = ["keyboard": "section:retakes,type:j,type:a,type: ,type:\r"]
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
