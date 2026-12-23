#!/bin/bash
# Author: Claude Opus 5.6 Low
# Date: 23-December-2026
# PURPOSE: Build Swan Singer.app into dist/. Pass --install to also copy it to /Applications, or --release to
#          make the zip that goes on the GitHub releases page.
#          A normal build is signed with the first Apple Development identity on this Mac, or ad hoc if there is
#          none. A release build runs on Apple and Intel chips and is always ad hoc, because an Apple Development
#          signature carries the builder's name or email address.
# SRP/DRY check: Pass - packaging only; scripts/build-engine.sh refreshes the ciphers.
set -euo pipefail
cd "$(dirname "$0")/.."
chips=(); [[ "${1:-}" == "--release" ]] && chips=(--arch arm64 --arch x86_64)
swift build -c release ${chips[@]+"${chips[@]}"}
built="$(swift build -c release ${chips[@]+"${chips[@]}"} --show-bin-path)"
app="dist/Swan Singer.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$built/SwanSinger" "$app/Contents/MacOS/SwanSinger"
cp Sources/SwanCore/Resources/*.js Sources/SwanCore/Resources/token-families.json "$app/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md licenses/Apache-2.0.txt "$app/Contents/Resources/"
icons="$(mktemp -d)"; trap 'rm -rf "$icons"' EXIT
swift scripts/make-icon.swift "$icons/AppIcon.iconset"
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp Info.plist "$app/Contents/Info.plist"
identity=""
if [[ "${1:-}" != "--release" ]]; then
  identity="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
fi
codesign --force --options runtime --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--release" ]]; then
  zip="dist/SwanSinger-$(defaults read "$PWD/Info" CFBundleShortVersionString)-mac.zip"
  rm -f "$zip"; ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"
  echo "zipped $zip"
fi
if [[ "${1:-}" == "--install" ]]; then
  # Replace only our own app, never something else that happens to share the name.
  target="/Applications/Swan Singer.app"
  if [[ -e "$target" && "$(defaults read "$target/Contents/Info" CFBundleIdentifier)" != net.markbarney.swansinger ]]; then
    echo "A different Swan Singer.app is already in /Applications; not replacing it." >&2; exit 1
  fi
  rm -rf "$target"; ditto "$app" "$target"
fi
echo "built $app"
