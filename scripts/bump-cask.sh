#!/bin/sh
# Points the Homebrew cask at a release that is already published.
#
#   VERSION=0.2.0 ./scripts/bump-cask.sh
#
# Needs the tap checked out by Homebrew: brew tap rollenasistores/rackside
set -eu
cd "$(dirname "$0")/.."

: "${VERSION:?Set VERSION, for example VERSION=0.2.0}"
REPO="${REPO:-https://github.com/rollenasistores/rackside}"
TAP="$(brew --repository rollenasistores/rackside)"
CASK="$TAP/Casks/rackside.rb"
[ -f "$CASK" ] || { echo "No cask at $CASK. Run: brew tap rollenasistores/rackside" >&2; exit 1; }

# Hash what people will actually download, not the local build.
SUM="$(curl -fsSL "$REPO/releases/download/v$VERSION/Rackside.dmg" | shasum -a 256 | cut -d' ' -f1)"

sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SUM\"/" "$CASK"
brew style rollenasistores/rackside

git -C "$TAP" add Casks/rackside.rb
git -C "$TAP" -c user.name="$(git config user.name)" -c user.email="$(git config user.email)" commit -m "Rackside $VERSION"
git -C "$TAP" push
echo "The cask now installs Rackside $VERSION."
