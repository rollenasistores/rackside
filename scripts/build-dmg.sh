#!/bin/sh
# Packs build/Rackside.app into build/Rackside.dmg: a window with the app and a
# shortcut to Applications to drag it onto. Run ./scripts/build-app.sh first.
set -eu
cd "$(dirname "$0")/.."

APP=build/Rackside.app
DMG=build/Rackside.dmg
VOLUME=Rackside
[ -d "$APP" ] || { echo "Build the app first: ./scripts/build-app.sh" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'hdiutil detach "$MOUNT" -quiet 2>/dev/null || true; rm -rf "$WORK"' EXIT
MOUNT="$WORK/mount"

# A writable image to lay out, then a compressed read-only copy to ship.
SIZE=$(( $(du -sm "$APP" | cut -f1) + 20 ))
hdiutil create -quiet -size "${SIZE}m" -fs HFS+ -volname "$VOLUME" "$WORK/rw.dmg"
mkdir "$MOUNT"
hdiutil attach "$WORK/rw.dmg" -quiet -noautoopen -mountpoint "$MOUNT"

cp -R "$APP" "$MOUNT/"
ln -s /Applications "$MOUNT/Applications"
mkdir "$MOUNT/.background"
cp Resources/dmg/background.tiff "$MOUNT/.background/background.tiff"
cp Resources/AppIcon.icns "$MOUNT/.VolumeIcon.icns"
SetFile -a C "$MOUNT" 2>/dev/null || true

# Finder stores the window's size, background and icon positions on the volume.
# Without access to Finder the image still works, with a plain window.
osascript <<SCRIPT || echo "Finder was not available; the window will use the default layout." >&2
tell application "Finder"
    set theDisk to (POSIX file "$MOUNT" as alias)
    open theDisk
    set theWindow to container window of theDisk
    set current view of theWindow to icon view
    set toolbar visible of theWindow to false
    set statusbar visible of theWindow to false
    set bounds of theWindow to {200, 160, 840, 588}
    set theOptions to icon view options of theWindow
    set arrangement of theOptions to not arranged
    set icon size of theOptions to 112
    set text size of theOptions to 13
    set background picture of theOptions to file ".background:background.tiff" of theDisk
    set position of item "Rackside.app" of theDisk to {170, 196}
    set position of item "Applications" of theDisk to {470, 196}
    update theDisk without registering applications
    delay 1
    close theWindow
end tell
SCRIPT

sync
hdiutil detach "$MOUNT" -quiet
rm -f "$DMG"
hdiutil convert "$WORK/rw.dmg" -quiet -format UDZO -imagekey zlib-level=9 -o "$DMG"
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1)"
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
if [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
else
    codesign --sign - "$DMG" 2>/dev/null || true
fi
echo "Built $DMG"
