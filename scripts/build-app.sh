#!/bin/sh
# Builds a release Rackside.app into ./build. Run from anywhere: ./scripts/build-app.sh
set -eu
cd "$(dirname "$0")/.."

# SwiftUI needs the full Xcode toolchain; use it even when the command line tools are selected.
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION="${VERSION:-0.1.3}"
# A universal binary (Apple silicon and Intel), without this machine's paths in it.
FLAGS="-c release --arch arm64 --arch x86_64 -Xswiftc -file-prefix-map -Xswiftc $PWD=. -Xcc -ffile-prefix-map=$PWD=."
swift build $FLAGS --product Rackside
PRODUCTS="$(swift build $FLAGS --show-bin-path)"
BIN="$PRODUCTS/Rackside"

APP=build/Rackside.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/Rackside"
# Sparkle installs updates. The binary looks for it next to itself unless told where the bundle keeps it.
ditto "$PRODUCTS/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Rackside" 2>/dev/null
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
    <key>SUFeedURL</key><string>${RACKSIDE_FEED_URL:-https://rackside.cloud/appcast.xml}</string>
    <key>SUPublicEDKey</key><string>${RACKSIDE_UPDATE_KEY:-WG0YSooppf26Fz2gIinqYaYR0/WF/LrTxvZLJlPEq9I=}</string>
    <key>SUEnableAutomaticChecks</key><true/>
    <key>RacksideWebURL</key><string>${RACKSIDE_WEB_URL:-https://rackside.cloud}</string>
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

# Sign inside out. Uses Developer ID Application if available (or $SIGN_IDENTITY),
# falling back to ad-hoc signing for local development.
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1)"
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi

SIGN_FLAGS="--force --sign"
if [ "$SIGN_IDENTITY" != "-" ]; then
    SIGN_FLAGS="--force --options runtime --timestamp --sign"
fi

SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" "$SPARKLE/XPCServices/Installer.xpc"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" "$SPARKLE/Autoupdate"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" "$SPARKLE/Updater.app"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign $SIGN_FLAGS "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP (signed with: $SIGN_IDENTITY)"
