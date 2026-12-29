#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/NoSleepCheck.app
mkdir -p "$app/Contents/MacOS"
swiftc Tools/InteractionCheck.swift -o "$app/Contents/MacOS/NoSleepCheck"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>NoSleepCheck</string>
<key>CFBundleIdentifier</key><string>local.nosleep.check</string>
<key>CFBundleName</key><string>NoSleepCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
</dict></plist>
PLIST
codesign -s - --force "$app"
exec "$app/Contents/MacOS/NoSleepCheck"
