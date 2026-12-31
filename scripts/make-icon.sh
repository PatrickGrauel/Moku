#!/bin/bash
# Redraws Assets/AppIcon.icns from the mark in Sources/Thor/Mark.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir "$work/AppIcon.iconset"
swiftc -target "$(uname -m)-apple-macosx14.0" Sources/Thor/Mark.swift scripts/icon/main.swift -o "$work/draw"
"$work/draw" "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o Assets/AppIcon.icns
echo "Drew Assets/AppIcon.icns"
