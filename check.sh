#!/bin/sh
# Verify Attic: tests, then the built app on synthetic and demo libraries.
# No Photos access, and none of your photos. Independent parts run at the same time.
cd "$(dirname "$0")"
T=$(mktemp -d)
run() { name=$1; shift; { "$@" > "$T/$name.log" 2>&1; echo $? > "$T/$name.code"; } & }
report() {  # wait for the parts named, print what they said, stop on red
  wait; bad=0
  for n in "$@"; do grep -v "Compiling\|Building\|^\[" "$T/$n.log" | tail -${LINES_SHOWN:-20}; [ "$(cat "$T/$n.code")" = 0 ] || { echo "check: $n failed"; bad=1; }; done
  [ $bad -eq 0 ] || exit 1
}
out=$(scripts/test.sh 2>&1) || { echo "$out" | grep -E "✘|error:" | head -20; echo "check: tests failed"; exit 1; }
echo "$out" | grep "Test run with"
CONFIG=debug scripts/build-app.sh >/dev/null || exit 1
CONFIG=debug CHECK=1 scripts/build-app.sh >/dev/null || exit 1
plutil -lint dist/Attic.app/Contents/Info.plist >/dev/null || exit 1
swiftc -O scripts/window-check.swift -o "$T/wc" || exit 1
A=dist/Attic.app/Contents/MacOS/Attic
$A --make-fixture "$T/fixture" >/dev/null && cp -R "$T/fixture" "$T/fixture2" && $A --make-demo "$T/demo" >/dev/null || exit 1

snapshots() {
  $A --snapshot "$T/shots" "$T/fixture2" > "$T/snap.txt"
  if grep "rendered nothing" "$T/snap.txt"; then return 1; fi
  n=$(ls "$T/shots" | wc -l | tr -d ' ')
  [ "$n" -eq 7 ] || { echo "expected 7 snapshots, got $n in $T/shots"; return 1; }
}
# The real window, after the actions that have broken it before, and on first launch.
run window-delete "$T/wc" dist/Attic.app "$T/fixture" "section:marked,confirm-all,delete"
run window-first "$T/wc" dist/Attic.app "$T/demo" "" --expect "3 groups" --reject "No duplicates left"
run window-welcome "$T/wc" dist/Attic.app "$T/demo" "" --start welcome --expect "never leave this Mac"
run snapshots snapshots
run privacy scripts/privacy-check.sh
run public scripts/public-check.sh
report window-delete window-first window-welcome snapshots privacy public
# Every control, used through the accessibility API on fresh demo libraries.
run walks scripts/walks.sh
report walks
echo "check: all green (snapshots in $T/shots)"
