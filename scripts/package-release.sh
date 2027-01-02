#!/bin/bash
# Package SilverNotes release assets (macOS; run in CI from build-app.sh,
# or locally on a Mac with SN_PACKAGE=1 ./build-app.sh):
#   SilverNotes-app-v<VERSION>.zip        app at zip root (updater asset)
#   SilverNotes-v<VERSION>.dmg            Silver Minimal drag-to-Applications
#   SilverNotes-Uninstaller-v<VERSION>.zip
# Assets land in the repo root and are copied to dist/probe-output/release/
# so the existing CI artifact upload carries them (the workflow file
# itself cannot be edited by the GitHub App — no Workflows permission).
set -euo pipefail
# Surface the failing step as a CI annotation (logs are not always readable).
trap 'echo "::error::package-release failed at line $LINENO: $BASH_COMMAND"' ERR
cd "$(dirname "$0")/.."
VERSION=$(grep -m1 '^VERSION=' build-app.sh | cut -d'"' -f2)
echo "== Packaging SilverNotes v$VERSION release assets =="

test -s dist/SilverNotes.app/Contents/Resources/AppIcon.icns
cmp dist/SilverNotes.app/Contents/Resources/AppIcon.icns AppIcon.icns
PLIST_VERSION=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' \
  dist/SilverNotes.app/Contents/Info.plist)
echo "bundle version: $PLIST_VERSION (expected $VERSION)"
test "$PLIST_VERSION" = "$VERSION"

# Signature gate (Jan 2 2027 audit): packaging must never ship an
# unsigned or modified-after-signing bundle — that is the Gatekeeper
# "app is damaged" failure. Verify the app as built, the copy inside
# the updater zip, the copy inside the DMG, and the uninstaller.
verify_signed() {
  codesign --verify --deep --strict --verbose=2 "$1"
  local info; info=$(codesign -dv "$1" 2>&1)
  case "$info" in *"Signature=adhoc"*) ;; *) echo "ERROR: not ad-hoc signed: $1" >&2; return 1;; esac
  lipo -verify_arch arm64 x86_64 "$1/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$1/Contents/Info.plist")"
  echo "signature verified (ad-hoc, universal): $1"
}
verify_signed dist/SilverNotes.app

(cd dist && zip -qr "../SilverNotes-app-v$VERSION.zip" SilverNotes.app)
unzip -l "SilverNotes-app-v$VERSION.zip" | head -8
unzip -t "SilverNotes-app-v$VERSION.zip" | tail -1
ZIPCHECK=$(mktemp -d)
ditto -x -k "SilverNotes-app-v$VERSION.zip" "$ZIPCHECK"
verify_signed "$ZIPCHECK/SilverNotes.app"
cmp "$ZIPCHECK/SilverNotes.app/Contents/MacOS/SilverNotes" \
    dist/SilverNotes.app/Contents/MacOS/SilverNotes
rm -rf "$ZIPCHECK"

python3 -c 'import PIL, dmgbuild' 2>/dev/null || \
  python3 -m pip install --quiet --user pillow dmgbuild || \
  python3 -m pip install --quiet --break-system-packages pillow dmgbuild
python3 -c 'import PIL, dmgbuild; print("pillow + dmgbuild ok")'
python3 scripts/make-assets.py --backgrounds-only
python3 -m dmgbuild -s scripts/dmg-settings.py "SilverNotes" "SilverNotes-v$VERSION.dmg"
hdiutil verify "SilverNotes-v$VERSION.dmg"

MOUNT=$(mktemp -d)
hdiutil attach "SilverNotes-v$VERSION.dmg" -mountpoint "$MOUNT" -nobrowse -readonly
ls -la "$MOUNT"
test -d "$MOUNT/SilverNotes.app"
test -L "$MOUNT/Applications"
test "$(readlink "$MOUNT/Applications")" = "/Applications"
test -s "$MOUNT/SilverNotes.app/Contents/Resources/AppIcon.icns"
cmp "$MOUNT/SilverNotes.app/Contents/Resources/AppIcon.icns" AppIcon.icns
verify_signed "$MOUNT/SilverNotes.app"
cmp "$MOUNT/SilverNotes.app/Contents/MacOS/SilverNotes" \
    dist/SilverNotes.app/Contents/MacOS/SilverNotes
echo "::notice::DMG root listing: $(ls -a "$MOUNT" | tr '\n' ' ')"
find "$MOUNT" -maxdepth 2 -name '*background*' -print
test -n "$(find "$MOUNT" -maxdepth 2 -name '*background*' -print -quit)"
test -f "$MOUNT/.DS_Store"
hdiutil detach "$MOUNT"
echo "DMG contents verified: app + new icon, Applications symlink, background, .DS_Store layout"

bash scripts/build-uninstaller.sh
verify_signed "dist/Uninstall SilverNotes.app"
cat > dist/README-uninstall.txt <<'EOF'
Uninstall SilverNotes
======================
Double-click "Uninstall SilverNotes.app". It is ad-hoc signed
(not notarized), so on first launch macOS may block it:
right-click the app and choose Open, then Open again. If macOS
instead says it "is damaged and can't be opened", remove the
download quarantine flag in Terminal, then open it normally:
  xattr -dr com.apple.quarantine "/path/to/Uninstall SilverNotes.app"
Only do this for a copy downloaded from the SilverNotes
releases on GitHub.

It asks whether to keep your notes (default) or remove
everything, quits SilverNotes, and moves SilverNotes.app to
the Trash. "Remove everything" also moves your notes
(~/Library/Application Support/SilverNotes), preferences,
caches and saved state to the Trash. Nothing is permanently
deleted — anything can be put back from the Trash.
EOF
(cd dist && zip -qr "../SilverNotes-Uninstaller-v$VERSION.zip" \
  "Uninstall SilverNotes.app" README-uninstall.txt)
unzip -l "SilverNotes-Uninstaller-v$VERSION.zip"
UNCHECK=$(mktemp -d)
ditto -x -k "SilverNotes-Uninstaller-v$VERSION.zip" "$UNCHECK"
verify_signed "$UNCHECK/Uninstall SilverNotes.app"
rm -rf "$UNCHECK"

# README install GIF, rendered from the shipped C assets; published as a
# release asset (binary, so it cannot ride the text-only repo push) and
# linked from the README install section.
python3 scripts/make-install-gif.py
mkdir -p dist/probe-output/release
cp "SilverNotes-app-v$VERSION.zip" "SilverNotes-v$VERSION.dmg" \
   "SilverNotes-Uninstaller-v$VERSION.zip" dist/SilverNotes-install.gif \
   dist/probe-output/release/
shasum -a 256 "SilverNotes-app-v$VERSION.zip" "SilverNotes-v$VERSION.dmg" \
  "SilverNotes-Uninstaller-v$VERSION.zip" dist/SilverNotes-install.gif
ls -la "SilverNotes-app-v$VERSION.zip" "SilverNotes-v$VERSION.dmg" \
  "SilverNotes-Uninstaller-v$VERSION.zip" dist/SilverNotes-install.gif
echo "== Release assets packaged =="
