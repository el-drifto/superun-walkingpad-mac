#!/bin/bash
# Builds WalkingPad.app (menu bar app) without Xcode.
# Universal binary (Apple Silicon + Intel), ad-hoc signed.
#   ./build.sh                 -> build/WalkingPad.app
#   VERSION=1.1.0 ./build.sh   -> sets the version shown in "About"
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-1.0.2}"
BUILD="${BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
APP="build/WalkingPad.app"
OBJ="build/obj"

rm -rf "$APP" "$OBJ"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$OBJ"

for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$ARCH-apple-macosx14.0" \
    Sources/*.swift -o "$OBJ/WalkingPad-$ARCH"
done
lipo -create "$OBJ/WalkingPad-arm64" "$OBJ/WalkingPad-x86_64" -output "$APP/Contents/MacOS/WalkingPad"
rm -rf "$OBJ"

cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/de.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>CFBundleName</key><string>WalkingPad</string>
  <key>CFBundleDisplayName</key><string>WalkingPad</string>
  <key>CFBundleIdentifier</key><string>de.szturmaj.walkingpad</string>
  <key>CFBundleExecutable</key><string>WalkingPad</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.healthcare-fitness</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Benjamin Szturmaj · GPL-3.0</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>WalkingPad connects to your treadmill over Bluetooth to control it.</string>
</dict>
</plist>
PLIST

# Sign with a stable certificate if available, so macOS keeps the Bluetooth
# permission across rebuilds and updates. Falls back to ad-hoc signing.
SIGN_IDENTITY="${SIGN_IDENTITY:-Benjamin Szturmaj (WalkingPad)}"
if security find-identity -p codesigning 2>/dev/null | grep -q "\"$SIGN_IDENTITY\""; then
  codesign --force --sign "$SIGN_IDENTITY" "$APP"
  SIGNED_WITH="$SIGN_IDENTITY"
else
  codesign --force --sign - "$APP"
  SIGNED_WITH="ad-hoc"
fi
echo "Built $APP (version $VERSION, build $BUILD, signed: $SIGNED_WITH)"
