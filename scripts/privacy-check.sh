#!/bin/sh
# Prove the promise: the app as it ships cannot reach the internet.
# 1. The signed entitlements ask for photos and Pictures, and no network.
# 2. That build asks for apple.com and macOS refuses, while the same code
#    without the sandbox gets through (so "blocked" never just means offline).
# Uses dist/AtticCheck.app (same sandbox, its own id), never your real library.
set -e
cd "$(dirname "$0")/.."
[ -d dist/AtticCheck.app ] || CONFIG=debug CHECK=1 scripts/build-app.sh >/dev/null
ENT=$(codesign -d --entitlements - --xml dist/AtticCheck.app 2>/dev/null)
echo "$ENT" | grep -q "com.apple.security.app-sandbox" || { echo "privacy-check: FAILED, the app is not sandboxed"; exit 1; }
! echo "$ENT" | grep -q "security.network" || { echo "privacy-check: FAILED, the app asks for network access"; exit 1; }
dist/AtticCheck.app/Contents/MacOS/Attic --export-check 2>/dev/null || { echo "privacy-check: FAILED, the sandboxed app could not export to Pictures"; exit 1; }
BIN=$(swift build -c debug --show-bin-path)/Attic
"$BIN" --privacy-check >/dev/null 2>&1 && { echo "privacy-check: no network entitlement; request test skipped (this Mac is offline)"; exit 0; }
out=$(dist/AtticCheck.app/Contents/MacOS/Attic --privacy-check 2>/dev/null) || { echo "privacy-check: FAILED: $out"; exit 1; }
echo "$out" | grep -q "sandbox: app.attic.check" || { echo "privacy-check: FAILED, it ran outside the sandbox: $out"; exit 1; }
echo "privacy-check: no network entitlement, and macOS blocked the request"
