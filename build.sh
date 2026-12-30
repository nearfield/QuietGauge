#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="build/QuietGauge.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift -module-cache-path build/ModuleCache Tools/RenderIcon.swift
iconutil -c icns build/QuietGauge.iconset -o "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>QuietGauge</string>
<key>CFBundleIdentifier</key><string>io.github.nearfield.QuietGauge</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleName</key><string>QuietGauge</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>1.0.4</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
swiftc -O -module-cache-path "build/ModuleCache" Sources/main.swift -o "$app/Contents/MacOS/QuietGauge"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
