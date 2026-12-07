#!/bin/sh
# Builds a release Rackside.app into ./build. Run from anywhere: ./scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."

# SwiftUI needs the full Xcode toolchain; use it even when the command line tools are selected.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION="${VERSION:-0.1.0}"
# A universal binary (Apple silicon and Intel), without this machine's paths in it.
FLAGS="-c release --arch arm64 --arch x86_64 -Xswiftc -file-prefix-map -Xswiftc $PWD=. -Xcc -ffile-prefix-map=$PWD=."
swift build $FLAGS --product Rackside
BIN="$(swift build $FLAGS --show-bin-path)/Rackside"

APP=build/Rackside.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Rackside"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Rackside</string>
    <key>CFBundleDisplayName</key><string>Rackside</string>
    <key>CFBundleIdentifier</key><string>app.rackside.Rackside</string>
    <key>CFBundleExecutable</key><string>Rackside</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>RacksideWebURL</key><string>${RACKSIDE_WEB_URL:-https://rackside.rollenasistores.cloud}</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key><string>app.rackside.Rackside.auth</string>
            <key>CFBundleURLSchemes</key><array><string>rackside</string></array>
        </dict>
    </array>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough to run on this Mac. Distributing it needs a Developer ID and notarization.
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "Built $APP"
