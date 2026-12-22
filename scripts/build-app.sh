#!/bin/bash
# Author: Claude Opus 5.6 Low
# Date: 22-December-2026
# PURPOSE: Build a signed DASH.app into dist/. Pass --install to also copy it to /Applications.
#          Signs with the first Apple Development identity on this Mac, or ad hoc if there is none.
# SRP/DRY check: Pass - packaging only; scripts/build-engine.sh refreshes the ciphers.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app=dist/DASH.app
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/DashMac "$app/Contents/MacOS/DASH"
cp Sources/DashCore/Resources/*.js "$app/Contents/Resources/"
icons="$(mktemp -d)"; trap 'rm -rf "$icons"' EXIT
swift scripts/make-icon.swift "$icons/AppIcon.iconset"
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp Info.plist "$app/Contents/Info.plist"
identity="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
codesign --force --options runtime --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--install" ]]; then
  # Replace only our own app, never something else that happens to share the name.
  target=/Applications/DASH.app
  if [[ -e "$target" && "$(defaults read "$target/Contents/Info" CFBundleIdentifier)" != net.markbarney.dash ]]; then
    echo "A different DASH.app is already in /Applications; not replacing it." >&2; exit 1
  fi
  rm -rf "$target"; ditto "$app" "$target"
fi
echo "built $app"
