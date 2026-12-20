#!/bin/sh
# Use Attic end to end through the accessibility API (scripts/walks/main.swift
# explains how). With no names, all walks run in three lanes at once.
#   scripts/walks.sh [walk...] | --gif [folder]
set -e
cd "$(dirname "$0")/.."
mkdir -p dist
swiftc -O scripts/walks/*.swift -o dist/walks
if [ "$1" = "--gif" ]; then  # light and dark at the same time
  dist/walks dist/Attic.app --gif "${2:-docs/demo}" light & a=$!
  dist/walks dist/Attic.app --gif "${2:-docs/demo}" dark && wait $a
  exit
fi
[ $# -eq 0 ] || exec dist/walks dist/Attic.app "$@"
T=$(mktemp -d); pids=""
for lane in "welcome first-launch duplicates-by-clicks" "all-look-right look-closer keyboard" "same-spot retakes-delete best-of-export-rename-skip menus-and-rescan"; do
  dist/walks dist/Attic.app $lane > "$T/$(echo "$lane" | cut -d' ' -f1)" 2>&1 & pids="$pids $!"
done
bad=0; for p in $pids; do wait "$p" || bad=1; done
cat "$T"/* | grep -v "all walks passed" | sort -u
[ $bad -eq 0 ] && echo "e2e: all walks passed"
exit $bad
