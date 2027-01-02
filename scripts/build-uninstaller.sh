#!/bin/bash
# Build "Uninstall SilverNotes.app" into dist/ (macOS only; run in CI).
# Ad-hoc signed like the main app — first launch: right-click > Open.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="dist/Uninstall SilverNotes.app"
VERSION=$(grep -m1 '^VERSION=' build-app.sh | cut -d'"' -f2)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos13.0 -o /tmp/uninstall-arm64 scripts/Uninstaller.swift
swiftc -O -target x86_64-apple-macos13.0 -o /tmp/uninstall-x86_64 scripts/Uninstaller.swift
lipo -create /tmp/uninstall-arm64 /tmp/uninstall-x86_64 \
  -output "$APP/Contents/MacOS/UninstallSilverNotes"
chmod +x "$APP/Contents/MacOS/UninstallSilverNotes"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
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
  <key>CFBundleShortVersionString</key> <string>$VERSION</string>
  <key>CFBundleVersion</key>         <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>  <string>13.0</string>
  <key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST
# Sign last (nothing writes into the bundle after this), then verify
# the seal — an unsigned/modified helper is what Gatekeeper calls
# "damaged". Ad-hoc: right-click > Open on first launch.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
SIGN_INFO=$(codesign -dv "$APP" 2>&1)
case "$SIGN_INFO" in *"Signature=adhoc"*) ;; *) echo "ERROR: uninstaller not ad-hoc signed" >&2; exit 1;; esac
case "$SIGN_INFO" in *"Identifier=io.starterdev.silvernotes.uninstaller"*) ;; *) echo "ERROR: wrong uninstaller signing identifier" >&2; exit 1;; esac
lipo -verify_arch arm64 x86_64 "$APP/Contents/MacOS/UninstallSilverNotes"
echo "Signature verified: ad-hoc, universal (arm64 + x86_64)"
echo "Done: $APP"
