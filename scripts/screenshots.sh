#!/bin/sh
# Regenerate everything the README shows, from the demo library
# (public-domain photos): stills in docs/screenshots, GIFs in docs/demo, light and
# dark, and docs/social.png. Needs Screen Recording and Accessibility for the terminal. About 30 s.
#   scripts/screenshots.sh [--stills]
set -e
cd "$(dirname "$0")/.."
CONFIG=debug scripts/build-app.sh >/dev/null
T=$(mktemp -d)
swiftc -O scripts/window-check.swift -o "$T/wc"
dist/Attic.app/Contents/MacOS/Attic --make-demo "$T/demo" >/dev/null
mkdir -p docs/screenshots
shot() {  # name, steps, extra window-check arguments
  for look in light dark; do
    cp -R "$T/demo" "$T/$1-$look"
    "$T/wc" dist/Attic.app "$T/$1-$look" "$look,size:1280x800,$2" --save "docs/screenshots/$1-$look.png" $3 $4 >/dev/null
    sips -Z 1600 "docs/screenshots/$1-$look.png" >/dev/null
    echo "screenshots: $1-$look"
  done
}
( [ "$1" = "--stills" ] || scripts/walks.sh --gif docs/demo ) & gifs=$!
shot welcome "wait" --start welcome & a=$!
shot duplicates "section:duplicates" & b=$!
shot marked "confirm-all,section:marked" & c=$!
wait $a; wait $b; wait $c
dist/Attic.app/Contents/MacOS/Attic --make-social docs/social.png   # the link preview; upload it in the repo's settings
wait $gifs
