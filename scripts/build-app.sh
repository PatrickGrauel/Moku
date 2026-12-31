#!/bin/bash
# Builds build/Moku.app. Usage: scripts/build-app.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."
config="${1:-release}"
swift build -c "$config" --product Thor
app="build/Moku.app"; [ "$config" = debug ] && app="build/Moku-debug.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c "$config" --show-bin-path)/Thor" "$app/Contents/MacOS/Moku"
cp Assets/AppIcon.icns "$app/Contents/Resources/"
# The identifier keeps the old name: macOS ties the Accessibility permission to it.
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.thor.focus$([ "$config" = debug ] && echo .debug)</string>
<key>CFBundleName</key><string>Moku</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>Moku</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# A stable signature keeps the Accessibility permission across rebuilds; without a certificate, sign ad hoc.
identity="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
codesign --force --sign "${identity:--}" "$app"
echo "Built $app"
