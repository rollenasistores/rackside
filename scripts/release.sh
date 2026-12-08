#!/bin/sh
# Builds everything one release needs into ./build:
#   Rackside.dmg            what people download the first time
#   Rackside-<version>.zip  what the app downloads to update itself
#   appcast.xml             the list Sparkle reads, with the zip's signature
#
#   VERSION=0.2.0 ./scripts/release.sh
#
# The signature is made with the private key in ~/.config/rackside/sparkle_private_key
# (or $SPARKLE_KEY_FILE). Its public half is in the app's Info.plist. Lose the private key
# and installed copies can no longer be updated, so keep a copy somewhere safe.
set -eu
cd "$(dirname "$0")/.."

: "${VERSION:?Set VERSION, for example VERSION=0.2.0}"
REPO="${REPO:-https://github.com/rollenasistores/rackside}"
KEY="${SPARKLE_KEY_FILE:-$HOME/.config/rackside/sparkle_private_key}"
[ -f "$KEY" ] || { echo "No signing key at $KEY" >&2; exit 1; }

export VERSION
./scripts/build-app.sh
./scripts/build-dmg.sh

ZIP="build/Rackside-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --sequesterRsrc --keepParent build/Rackside.app "$ZIP"

# Prints: sparkle:edSignature="..." length="..."
SIGNATURE="$(.build/artifacts/sparkle/Sparkle/bin/sign_update --ed-key-file "$KEY" "$ZIP")"

cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Rackside</title>
    <link>$REPO/releases</link>
    <item>
      <title>Rackside $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>$REPO/releases/tag/v$VERSION</sparkle:fullReleaseNotesLink>
      <enclosure url="$REPO/releases/download/v$VERSION/Rackside-$VERSION.zip" type="application/octet-stream" $SIGNATURE />
    </item>
  </channel>
</rss>
XML

echo
echo "Ready. Publish with:"
echo "  gh release create v$VERSION build/Rackside.dmg $ZIP build/appcast.xml --title \"Rackside $VERSION\" --notes \"...\""
echo "Then point Homebrew at it:"
echo "  VERSION=$VERSION ./scripts/bump-cask.sh"
