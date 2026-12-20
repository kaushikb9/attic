# Attic

```sh
./check.sh     # tests, snapshots, the real window, the privacy check, e2e walks, public-safety scan (about 30 s)
./deploy.sh    # check, build release, install ~/Applications/Attic.app
./release.sh   # on a v* tag: check, build, package dist/Attic-<version>.dmg (+ Attic.dmg); --publish to release
```

If a `NOTES.local.md` exists next to this file, read it too. It holds the
owner's private notes and is never committed.

## What it is

A native Mac app (SwiftUI + PhotoKit) for looking after an Apple Photos
library. It's named for the place you clear out and find the treasures in:
cleanup and keeping the best are the two halves of the app. Each job is a
sidebar section, so more tools can slot in later.

- **Duplicates**: the same picture more than once (re-saves, messaging-app
  copies, double imports), at any time apart. Keeper: favourite, then edited,
  then largest, then oldest.
- **Retakes**: several tries at one moment. Keeper chosen by faces, sharpness,
  exposure, composition and resolution, with a one-line reason.
- **Best of**: events by time, place and activity (beach, mountains, food,
  concert…), with three picks suggested each. Export sends ticked photos to
  `~/Pictures/best-of/`, with a `manifest.json`.
- **Ready to delete**: the photos you let go, deleted in one batch.
  Photos asks you to confirm, and deleted photos stay in Recently Deleted for
  30 days.

Hard boundaries:
- **Photos stay on the Mac, and macOS enforces it.** Analysis is Apple Vision,
  on-device, never an LLM provider. Release builds are sandboxed with no
  network entitlement (`scripts/Attic.entitlements`), so a connection is
  refused; `scripts/privacy-check.sh` proves it on every check. Never add
  `com.apple.security.network.*`. The one exception is opt-in: "Name places
  with Apple Maps" sends each event's approximate location to Apple, through
  a system service, which the sandbox allows. Keep every public claim true to
  that: "photos never leave", not "nothing ever does".
- **No iCloud downloads for analysis.** It uses the previews already on the
  Mac, falling back to smaller ones. Export fetches originals only for the
  photos you tick.
- **Exports keep the date taken and GPS, nothing else.** No camera, lens or
  serial numbers. At most 2400 px.
- **Nothing is deleted without Photos' own confirmation**, and never one by one.
- **Agents never look at the owner's photos.** Check the look with
  `--snapshot` on the synthetic fixture, and check real runs through
  `last-run.json` in the state folder (below), which holds counts only.

## How to run

- Requirements: macOS 15 or later on Apple Silicon, and the Xcode Command Line
  Tools (Xcode itself isn't needed).
- The app: `./deploy.sh`, then `open ~/Applications/Attic.app`. The first
  launch asks for Photos access. Each rebuild changes the ad-hoc signature, so
  macOS may ask again.
- State: `~/Library/Containers/app.attic.mac/Data/Library/Application
  Support/Attic/` for release builds (0.2.0 on), `~/Library/Application
  Support/Attic/` for debug builds and for 0.1.4 and older. The first release
  launch moves the old folder in (`scripts/container-migration.plist`), so an
  older version opened afterwards starts empty.
  - `state.json`: decisions per photo, Best of ticks and names, the
    place-name setting.
  - `features.json`: the analysis cache, keyed by photo id and modification
    date.
  - `last-run.json`: counts only.
- Overrides (debug builds; the sandbox can't read other folders): `ATTIC_HOME`, `ATTIC_BEST` (export folder), `ATTIC_FIXTURE` (use a
  folder library instead of Photos), `ATTIC_START` (`welcome` or `demo`),
  `ATTIC_SCRIPT` (scripted actions; fixture
  only). Steps are listed in `Sources/AtticKit/Script.swift`; `type:<keys>`
  sends keystrokes through the app's own event queue (`click:` does the same
  for mouse clicks), so the real window's
  keyboard shortcuts can be tested.
- The binary also runs as a tool (from `dist/` or `.build/`, not the sandboxed
  install, except the two checks):
  - `Attic --privacy-check` tries to reach apple.com and exits 0 if blocked;
    `--export-check` exports a demo event inside Pictures and removes it.
  - `Attic --bench [photos]` times the slow parts on a made-up library.
  - `Attic --make-social <png>` draws the link preview (`docs/social.png`).
  - `Attic --make-fixture <dir>` writes the synthetic library (generated
    shapes, designed feature prints, GPS in the files).
  - `Attic --snapshot <out> <fixture>` renders every section, light and dark,
    to PNG.
  - `Attic --make-icon <png>` draws the icon. It's drawn in code, so there's no
    binary asset.
  - `Attic --make-demo <dir>` writes the demo library: 19 public-domain photos
    (`Resources/Demo`, credits beside them, copied into the app), with designed
    analysis: 3 duplicate groups, 4 retake groups with 11 to let go, 3 events.
    Each retake group is one photo that `Demo.swift` crops, tilts, blurs or
    darkens. The welcome page's "Try it on demo photos" opens the same one in a
    temporary folder. New demo photos must be CC0, with no recognisable faces.
- `scripts/screenshots.sh` regenerates every README picture from it, light and
  dark: stills (`window-check.swift --save`) and GIFs (`scripts/walks.sh --gif`,
  which presses real buttons, draws the pointer on afterwards and writes a GIF
  of only what changed, about 500 to 600 KB each). Needs Screen Recording and
  Accessibility permission.

Build pieces, all of which work with just the Command Line Tools:
- `swift build` compiles.
- `scripts/build-app.sh` wraps it into `dist/Attic.app`: Info.plist, icon via
  `sips` and `iconutil`, and an ad-hoc `codesign` with id `app.attic.mac`.
- `scripts/test.sh` is `swift test`, plus the Command Line Tools' Testing
  framework path when Xcode isn't selected (plain `swift test` fails there
  with "no such module Testing"). With Xcode it's plain `swift test`.

## How to verify

`./check.sh` runs these steps, the independent ones at the same time:
1. `AtticCoreTests`: grouping, ranking, events, naming and state.
2. `AtticKitTests`: every flow through `AppModel` on the fixture (confirm,
   all look right, let a whole group go, undo, relaunch memory, one-batch
   delete, cancelling Photos' prompt, welcome before access, the demo never
   touching your library, export keeping GPS but not the camera, re-export,
   rename moving the folder), the contrast of every text colour, plus real
   Vision on a synthetic image.
3. Builds the bundle and renders 7 snapshots.
4. **The real window** (`scripts/window-check.swift`): opens the app in the
   background (it never takes the keyboard) with scripted actions, captures
   the window, and fails if it drew blank. A blank window scores about 100
   colours from edge shading; a drawn one 800 or more. The threshold is 300.
   With `--expect`/`--reject` it also reads the window's text with Vision,
   on-device. It needs Screen Recording permission for the terminal, and
   without it the check says it was skipped.
5. **Privacy** (`scripts/privacy-check.sh`): `dist/AtticCheck.app` is the same
   code in the release's sandbox under its own id. It must have no network
   entitlement, must be refused a connection the unsandboxed build gets, and
   must still export to Pictures.
6. **e2e walks** (`scripts/walks.sh`, about 8 s in three lanes): each walk
   opens Attic in the background on a fresh copy of the demo library and uses
   it through the accessibility API, as VoiceOver would: it presses buttons,
   presses sidebar rows, chooses menu items, types into the rename field and
   reads the text back, waiting for each expectation rather than sleeping.
   Keyboard shortcuts go through `type:`. It never moves the mouse or takes
   the keyboard. Walks: `welcome`, `first-launch`, `duplicates-by-clicks`,
   `all-look-right`, `look-closer` (the photo viewer and the shortcuts list),
   `keyboard`, `same-spot` (repeated clicks at one point), `retakes-delete`, `best-of-export-rename-skip` and
   `menus-and-rescan`. Run one: `scripts/walks.sh keyboard`. Needs
   Accessibility permission for the terminal; without it, it says it was
   skipped.
7. **Public-safety scan** (`scripts/public-check.sh`): fails if a file
   (ignored ones aside) or any commit contains a pattern from the git-ignored `.public-denylist`
   (one regex per line). With no denylist, it says it was skipped.

Tests are named for the rule they hold. Views are thin: every button calls an
`AppModel` method, and the tests call those same methods.

What `check.sh` can't cover: real mouse clicks and drags (the walks press
controls through accessibility instead); "Name places with Apple Maps" (never
pressed, it would send locations to Apple); the Photos-access-denied page;
moving 0.1.4's decisions into the sandbox (tried on a throwaway app on
2026-12-20: they moved, and survived an update); and the PhotoKit calls
themselves (access, delete, iCloud originals). Check those by hand after
`./deploy.sh`, and read `last-run.json`.

## The look

Two looks that follow the Mac, chosen by the owner from three directions on
2026-12-20 (`Theme.swift`):
- **Darkroom** (dark): neutral charcoal, only the keeper stays lit, coral for
  the one big action.
- **Daylight** (light): white and sea blue, the keeper framed in blue.
- Both: equal-size photos, the reason as each group's headline, one accent
  button per page at most, keys behind the keyboard button.

## Reviewing: one answer per group

Chosen by the owner on 2026-12-20, because keeping and deleting could each be
said in three places.
- The photos are the control. Framed with a tick stays, faded goes, and a click
  switches it. The caption says only why a photo is weaker.
- Each group has "Looks right" and "Keep all", nothing else. There is no Skip
  (scroll past it) and no "Not retakes" (it did what "Keep all" does).
- Photos you let go wait in "Ready to delete". "Delete" appears only there,
  because only there does it delete. Elsewhere the words are "keep" and
  "let go".
- Each photo in "Ready to delete" shows why it lost and, in its corner, the one
  being kept instead (`Library.kept(insteadOf:keeping:)`). With none kept, it
  says so. A photo alone on that page gave no clue why it was there.
- "All look right" takes every suggestion in the section as one ⌘Z. It leaves
  out retakes whose dates disagree, which look alike but may be two occasions,
  and then says how many it takes.

## How it decides

The thresholds were set on a real ~650-photo library from the numbers. They
live in `Grouping.Tuning`, with notes.
- **Distance** is the Vision feature-print distance (unit vectors, 0 to 1.4).
  - Duplicates: at most 0.15, with difference hashes within 5 bits.
  - Retakes: average linkage cut at 0.45, and no pair in a group more than
    0.72 apart. 0.10 comes off the distance when shots are within 5 min, and
    0.03 within an hour. Time only nudges, because timestamps lie.
- **Ranking** scales each signal within the group, with a minimum spread per
  signal, so a 1% wobble never decides a keeper. A favourite always wins, and a
  signal nobody has adds nothing.
- **Events** split on 8 h gaps. Runs within 36 h and 150 km of each other merge
  into a trip when they're away from home. Home is the ~11 km cell with the
  most photos.
  - Name: place (if opted in), otherwise the activity, then the dates.
  - Activity: the Vision label group shown in at least 30% of the event.
- **Memory**: decisions are per photo in `state.json`. A group whose photos
  were all decided isn't shown again. When a new shot joins, the old ones show
  as "kept before". A group you haven't answered is asked again.

## Measured (2026-12-20, Apple M4)

- `Attic --bench` (made-up photos, release build), 5k / 20k photos: every
  look-alike 25 / 343 ms, one decision saved and redrawn 31 / 134 ms, cache
  read back 73 / 293 ms, cache 22 / 89 MB.
- Vision: 9 to 12 ms per photo, six at once. Only new or edited photos are
  looked at again.
- A real first scan (0.1.4, counts only): 1,472 photos looked at and 3 with no
  preview, 11.3 s including launch. The 0.2.0 code on the same library: about
  14 s. Public copy says "about 15 seconds".

## Known gaps

Measured or confirmed, deliberately not fixed yet:
- **No live library updates.** Photos added or deleted in Photos while Attic
  is open show up only after Rescan (⌘R); there's no PhotoKit change observer.
- **Thresholds come from one ~650-photo library.** Larger or very different
  libraries may want different cuts.
- **Decisions are per Mac.** `state.json` is local, so a second Mac on the
  same iCloud library starts fresh.
- Videos, Live Photo motion and iCloud-only photos (no preview on the Mac) are
  not looked at; the sidebar counts the iCloud-only ones.

## Deploy

- `./deploy.sh` installs to `~/Applications`. It refuses while Attic is open.
- Versions come from git. Every build (`deploy.sh` too) takes the latest `v*`
  tag, with `-dev` once the code has moved past it, so the installed app
  always says which code it is.
- `./release.sh` refuses unless HEAD is exactly a `v*` tag with a clean tree.
  It builds `dist/Attic-<version>.dmg` (the app plus an Applications link) and
  a copy named `Attic.dmg`, so the repo's
  `releases/latest/download/Attic.dmg` link always serves the newest one. The
  README links it relatively (`../../releases/…`), so no account name sits in
  the files. It also scans the built app for private data.
- To publish: `git tag -a v<next> -m "<what changed, for people>"` then
  `./release.sh --publish`. That pushes main and the tag and creates the
  GitHub release with both DMGs; the tag's message becomes its "What's new".
  `--publish` refuses a tag without a message.
- The app is ad-hoc signed, not notarized. On another Mac, macOS blocks the
  first launch: open System Settings › Privacy & Security and click **Open
  Anyway**. The README and release notes say so.
- Use `SKIP_CHECK=1` only when the deploy itself is the fix, and say so in the
  commit.

## Deferred (don't build unless asked)

- Developer ID signing and notarization. It needs an Apple Developer Program
  membership; `notarytool` and `stapler` are already in the Command Line Tools.
- Intel (x86_64) builds. A universal binary needs Xcode's build system.
- Homebrew cask, `.pkg` installer, auto-update. (Attic can't update itself:
  the sandbox has no network, on purpose.)
- A local model tie-breaker: tried in the prototype, slow, and it never changed
  a keeper.
- Videos and Live Photo motion.
- Real mouse clicks and drags in the e2e walks (CGEvent would take over the
  mouse while someone works; accessibility presses cover every button).

## Learned the hard way

- **Photos over AppleScript is not a foundation.** The prototype drove Photos
  with photoscript, which hung in `NSAppleScript compileAndReturnError` on a
  server thread. Moving it to a child process then hit Photos going silent
  after a relaunch. PhotoKit has neither problem.
- **PhotoKit returns nothing for `.highQualityFormat`** when only a small
  preview is on the Mac. That was 114 of 793 photos on the first real library.
  Fall back to `.fastFormat`, still without network.
- **Views must read observed state.** `StateStore` is a plain class. Views that
  read it directly never redrew (the Marked page, now Ready to delete, said "Nothing marked" while
  the sidebar said 5). AppModel keeps an observed copy, and every write goes
  through `save`.
- **A banner with `fixedSize(vertical:)` next to a `Spacer` blanked the whole
  window**, sidebar included, the moment a message appeared, which was right
  after the first real delete. AppKit logged "layoutSubtreeIfNeeded on a view
  which is already being laid out". Unit tests and snapshots can't see this;
  `window-check` can.
- **Synthetic shapes all look alike to Vision.** Fixture photos carry designed
  feature prints (`features.json`). Grouping is proven in the core tests with
  exact distances, and Vision gets its own test.
- **ImageRenderer can't draw native controls** (toggles and segmented pickers
  show 🚫 in snapshots), and dynamic `NSColor`s resolve against the drawing
  appearance. Snapshots set both the colour scheme and `NSAppearance`.
- **ImageIO drops `TIFFDateTime` when re-encoding.** Write
  `ExifDateTimeOriginal`.
- **Export file names must be path-safe.** A `/` in an id prefix pointed at a
  folder that didn't exist.
- **Judge an icon at Dock size, next to real icons.** The first "window" icon
  read as a pale disc with specks at 55 pt. The fix was one bold shape, prints
  two to three times bigger, no thin lines, and stronger colours. Then the
  teal wall went too: golden light filling the whole rounded square, and the
  prints. (macOS 26 puts icons that do not fill the square into a grey tile.)
- **`exit()` skips `defer`.** The window check left test apps running until
  every exit went through one function that closes them.
- **A test launch must never take the keyboard.** The "stale first section"
  (2026-09-26: Duplicates said "0 groups · No duplicates left to review") was
  no render bug. The capture launched Attic in front while the owner was
  typing elsewhere; the Duplicates list takes focus on appear, and one `s`
  (skip) or `a` (keep all) emptied it. The sidebar in that frame agreed (no
  count by Duplicates), which is what gave it away. Window checks now open the
  app with `activates = false`, and drive keys only through `type:`.
- **SwiftUI's accessibility tree is empty from inside the app.** It builds the
  tree only for an outside client, so the e2e walks drive Attic from a second
  process with the accessibility API, which also needs no focus.
- **Focus set in `onAppear` was lost on a section switch.** The new list wasn't
  in the window yet, focus fell back to the window, and every shortcut went
  nowhere after ⌘2 or the Go menu. The keyboard walk caught it; focus is now
  set one runloop turn later.
- **`build-app.sh` used to hide compile errors** (swift build prints them to
  stdout) and left the previous `dist/Attic.app` in place, so a broken build
  looked like a running one. It now prints the errors and exits 1.
- **A remembered "no windows" meant no window at all.** macOS stored it for the
  app's id, and every later launch came up with nothing on screen. `AtticApp`
  sets `ApplePersistenceIgnoreState`, and it's a single `Window`.
- **Inside the sandbox, home is a container** and `~/Pictures` is a link in it.
  Show people `exportFolder`, which resolves the link.
- **A sandboxed launch of the real id moves the real decisions.** Tests use
  `AtticCheck.app`, and the migration file never goes into it.
- **"The buttons sometimes freeze" was the page moving.** The message bar sat
  above the page, so the first "Looks right" pushed the next one 39 points down
  and further clicks in the same spot hit nothing (1 of 6 counted). The message
  now floats over the page. Nothing may shift what's under the pointer after a
  press. The walks press controls through accessibility, which finds a button
  wherever it went, so `same-spot` clicks a fixed point (`click:x/y/times/ms`
  in ATTIC_SCRIPT, through the app's own event queue; the mouse isn't moved).
- **Don't let macOS colour the sidebar.** A `List` selection greys out when the
  app is behind and turns bright blue when it's in front, and `SidebarRow`'s own
  colours didn't follow: dark text on blue, found by the owner on 2026-12-20.
  Every check runs with Attic behind, so none saw it. `Sidebar` is now plain
  buttons with its own highlight, the same in front or behind. Anything that
  changes when the window is in front can't be seen by the checks.
