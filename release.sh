#!/bin/bash
# Builds the universal app and packs it into build/WalkingPad.dmg
#   ./release.sh 1.0.0
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:?Usage: ./release.sh <version>}"
VERSION="$VERSION" ./build.sh

STAGE="build/dmg"
DMG="build/WalkingPad.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"

cp -R build/WalkingPad.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp Assets/dmg-guide.html "$STAGE/Anleitung – How to install.html"

hdiutil create -volname "WalkingPad" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"

echo "Created $DMG ($(du -h "$DMG" | cut -f1)), version $VERSION"
shasum -a 256 "$DMG"
