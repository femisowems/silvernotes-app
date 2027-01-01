#!/bin/bash
# Build "Uninstall SilverNotes.app" into dist/ (macOS only; run in CI).
# Ad-hoc signed like the main app — first launch: right-click > Open.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/Uninstall SilverNotes.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos13.0 -o /tmp/uninstall-arm64 scripts/Uninstaller.swift
swiftc -O -target x86_64-apple-macos13.0 -o /tmp/uninstall-x86_64 scripts/Uninstaller.swift
lipo -create /tmp/uninstall-arm64 /tmp/uninstall-x86_64 \
  -output "$APP/Contents/MacOS/UninstallSilverNotes"
chmod +x "$APP/Contents/MacOS/UninstallSilverNotes"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>            <string>Uninstall SilverNotes</string>
  <key>CFBundleDisplayName</key>     <string>Uninstall SilverNotes</string>
  <key>CFBundleIdentifier</key>      <string>io.starterdev.silvernotes.uninstaller</string>
  <key>CFBundleExecutable</key>      <string>UninstallSilverNotes</string>
  <key>CFBundleIconFile</key>        <string>AppIcon</string>
  <key>CFBundlePackageType</key>     <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>0.9.2</string>
  <key>CFBundleVersion</key>         <string>0.9.2</string>
  <key>LSMinimumSystemVersion</key>  <string>13.0</string>
  <key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "Done: $APP"
