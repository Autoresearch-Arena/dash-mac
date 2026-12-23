#!/bin/bash
# Author: Claude Opus 5.6 Low
# Date: 23-December-2026
# PURPOSE: Build Swan Singer.app into dist/. Pass --install to also copy it to /Applications, or --release to
#          make the zip that goes on the GitHub releases page (--finish completes one Apple was slow to approve).
#          A normal build is signed with the first Apple Development identity on this Mac, or ad hoc if there is
#          none. A release build runs on Apple and Intel chips. It is signed with the Developer ID Application
#          identity and approved by Apple through the account signed in to Xcode, so no password is needed here.
# SRP/DRY check: Pass - packaging only; scripts/build-engine.sh refreshes the ciphers.
set -euo pipefail
cd "$(dirname "$0")/.."
app="dist/Swan Singer.app"
archive="dist/SwanSinger.xcarchive"
if [[ "${1:-}" != "--finish" ]]; then
chips=(); [[ "${1:-}" == "--release" ]] && chips=(--arch arm64 --arch x86_64)
swift build -c release ${chips[@]+"${chips[@]}"}
built="$(swift build -c release ${chips[@]+"${chips[@]}"} --show-bin-path)"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$built/SwanSinger" "$app/Contents/MacOS/SwanSinger"
cp Sources/SwanCore/Resources/*.js Sources/SwanCore/Resources/token-families.json "$app/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md licenses/Apache-2.0.txt "$app/Contents/Resources/"
icons="$(mktemp -d)"; trap 'rm -rf "$icons"' EXIT
swift scripts/make-icon.swift "$icons/AppIcon.iconset"
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
cp Info.plist "$app/Contents/Info.plist"
kind="Apple Development"; stamp=()
if [[ "${1:-}" == "--release" ]]; then kind="Developer ID Application"; stamp=(--timestamp); fi
identity="$(security find-identity -v -p codesigning | awk -v kind="$kind" 'index($0, kind) {print $2; exit}')"
if [[ "${1:-}" == "--release" && -z "$identity" ]]; then
  echo "A release needs a Developer ID Application certificate on this Mac." >&2; exit 1
fi
codesign --force --options runtime ${stamp[@]+"${stamp[@]}"} --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
fi
if [[ "${1:-}" == "--release" ]]; then
  # Xcode only sends archives, so wrap the finished app in one.
  rm -rf "$archive"; mkdir -p "$archive/Products/Applications"
  ditto "$app" "$archive/Products/Applications/Swan Singer.app"
  team="$(codesign -dvv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
  value() { defaults read "$PWD/Info" "$1"; }
  cat > "$archive/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>ApplicationProperties</key><dict>
<key>ApplicationPath</key><string>Applications/Swan Singer.app</string>
<key>Architectures</key><array><string>arm64</string><string>x86_64</string></array>
<key>CFBundleIdentifier</key><string>$(value CFBundleIdentifier)</string>
<key>CFBundleShortVersionString</key><string>$(value CFBundleShortVersionString)</string>
<key>CFBundleVersion</key><string>$(value CFBundleVersion)</string>
<key>SigningIdentity</key><string>Developer ID Application</string>
<key>Team</key><string>$team</string></dict>
<key>ArchiveVersion</key><integer>2</integer>
<key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
<key>Name</key><string>Swan Singer</string><key>SchemeName</key><string>Swan Singer</string>
</dict></plist>
PLIST
  cat > "$icons/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>method</key><string>developer-id</string><key>destination</key><string>upload</string>
<key>signingStyle</key><string>manual</string><key>signingCertificate</key><string>Developer ID Application</string>
<key>teamID</key><string>$team</string></dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$icons/options.plist" -exportPath "$icons/sent"
  echo "sent to Apple; run this script with --finish once it is approved"
fi
if [[ "${1:-}" == "--release" || "${1:-}" == "--finish" ]]; then
  # Xcode signs the app again before sending it, so only the approved copy it hands back will do, and it needs the
  # same archive to find it. The first app from an account can take hours, so this waits about ten minutes and
  # --finish picks it up later without sending again.
  approved="$(mktemp -d)"
  for try in $(seq 1 40); do
    xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$approved" > "$approved/answer.txt" 2>&1 && break
    [[ $try -lt 40 && "${1:-}" == "--release" ]] || { grep error: "$approved/answer.txt" >&2; exit 1; }
    sleep 15
  done
  rm -rf "$app"; ditto "$approved/Swan Singer.app" "$app"; rm -rf "$approved"
  xcrun stapler validate "$app"
  spctl --assess --type execute "$app"
  zip="dist/SwanSinger-$(defaults read "$PWD/Info" CFBundleShortVersionString)-mac.zip"
  rm -f "$zip"
  ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"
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
