#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

echo "Building AGYTouchBar (release)..."
swift build -c release

APP_DIR="build/AGYTouchBar.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

cp ".build/release/AGYTouchBar" "$MACOS_DIR/AGYTouchBar"

cat > "$APP_DIR/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AGYTouchBar</string>
    <key>CFBundleIdentifier</key>
    <string>de.sumaberlin.AGYTouchBar</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AGYTouchBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "Ad-hoc signing $APP_DIR..."
codesign --force --deep --sign - "$APP_DIR"

echo "Done: $APP_DIR"
