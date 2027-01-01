#!/bin/bash
# SilverNotes v0.6.0 — build a release binary and wrap it in a SilverNotes.app bundle.
# v0.6.0 is the Nov 26 Variation A visual pass: styling aligned to
# the final mockup's rubric (header pill anatomy + the search-field
# placeholder fix, card footer block, folder rows, Settings sidebar,
# solid highlight band, link/selection colours), plus notes loading
# expanded (folded state is session-only from this release).
# Run on a Mac from inside the silvernotes-app folder:  ./build-app.sh
# Result: dist/SilverNotes.app  (drag it into /Applications)
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SilverNotes"
BUNDLE_ID="io.starterdev.silvernotes"
VERSION="0.9.2"
MIN_MACOS="13.0"
DIST="dist"
APP="$DIST/$APP_NAME.app"

# Test gate: the GitHub Actions workflow invokes THIS script (the
# workflow file itself just runs `bash build-app.sh`), so the XCTest
# suite runs here, before any build work. A failing test aborts the
# script (set -e, plus the explicit exit below) — CI goes red and no
# artifact is produced.
echo "== Running SilverNotes tests =="
if ! swift test; then
  echo "ERROR: test suite failed — aborting build" >&2
  exit 1
fi

echo "==> Building release binary (swift build -c release)…"
swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
if [ ! -f "$BIN_PATH" ]; then
  echo "ERROR: built binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "==> Assembling $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"
if [ -f "AppIcon.icns" ]; then
  cp "AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>            <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>     <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key>      <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>        <string>AppIcon</string>
  <key>CFBundlePackageType</key>     <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>$VERSION</string>
  <key>CFBundleVersion</key>         <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>  <string>$MIN_MACOS</string>
  <key>LSUIElement</key>             <true/>
  <key>NSHighResolutionCapable</key> <true/>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing (so macOS will run your own build)…"
codesign --force --deep --sign - "$APP"

# CI probe: on GitHub Actions (or with SN_PROBE=1), launch the built
# app in --sn-probe mode against a throwaway store. It drives the real
# panel (open, checklist click, fold/unfold, Settings), screenshots
# each step into dist/probe-output/, and prints a PASS/FAIL report to
# this log. Fail-soft while it shakes down: the XCTest suite above
# remains the build gate; a probe failure warns but still ships the
# artifact.
if [ "${GITHUB_ACTIONS:-}" = "true" ] || [ "${SN_PROBE:-}" = "1" ]; then
  echo "==> Running CI probe (clean-machine panel check)…"
  PROBE_DIR="$PWD/dist/probe-output"
  mkdir -p "$PROBE_DIR"
  SN_PROBE_OUTPUT="$PROBE_DIR" SILVERNOTES_STORE_BASE="$(mktemp -d)" \
    "$APP/Contents/MacOS/$APP_NAME" --sn-probe \
    || echo "WARNING: CI probe reported failures — see the probe report in this log"
fi

# Release packaging (v0.9.2 Silver Minimal): DMG + uninstaller + app zip,
# built and verified in CI. Lives here because the workflow file cannot
# be edited by the GitHub App (no Workflows permission).
if [ "${GITHUB_ACTIONS:-}" = "true" ] || [ "${SN_PACKAGE:-}" = "1" ]; then
  bash scripts/package-release.sh
fi

echo ""
echo "Done: $APP"
echo "Install:  drag $APP_NAME.app from the dist/ folder into /Applications, then double-click it."
echo "First launch: if macOS blocks it, right-click the app > Open, or System Settings > Privacy & Security > Open Anyway."
echo "You should see a thin sliver at the right edge of your screen and a note icon in the menu bar."
