#!/bin/bash
# Author: Claude Opus 5.6 (Max, later High)
# Date: 23-December-2026
# PURPOSE: Draws one screen of the app into a picture file, to look at a change without opening the app:
#            scripts/picture.sh <screen> <file.png> [width] [height] [light|dark]
#          The screen can also be Setup, the Settings window, which is always as big as what is in it.
#          It uses a home folder of its own, new and empty unless PICTURE_HOME names one with made-up files in it, so
#          real notes, chats, servers and settings are neither read nor changed. Nothing goes out on the network.
# SRP/DRY check: Pass - the drawing is Sources/SwanSinger/Picture.swift.
set -euo pipefail
file="$(cd "$(dirname "${2:?file}")" && pwd)/$(basename "$2")"
cd "$(dirname "$0")/.."
swift build 2>&1 | grep -E "error:|warning:" || true
home="${PICTURE_HOME:-$(mktemp -d)}"
CFFIXED_USER_HOME="$home" "$(swift build --show-bin-path)/SwanSinger" --picture "${1:?screen}" "$file" "${3:-1320}" "${4:-820}" "${5:-light}"
echo "$file"
