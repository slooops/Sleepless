#!/bin/bash
# Build Sleepless.zip for download: universal, Developer ID signed, notarized and stapled.
# Needs a Developer ID Application certificate, plus a notarytool login saved once with:
#   xcrun notarytool store-credentials slooops-notary --apple-id <apple id> --team-id B928V37KFD
set -euo pipefail

cd "$(dirname "$0")"
./build.sh

APP="build.noindex/Sleepless.app"
ZIP="build.noindex/Sleepless.zip"
BIN="$APP/Contents/MacOS/Sleepless"
IDENTITY="Developer ID Application: Jacob Sloop (B928V37KFD)"
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP/Contents/Info.plist")"

echo "Compiling universal binary..."
TMP="$(mktemp -d)"
for ARCH in arm64 x86_64; do
  swiftc -O -target "${ARCH}-apple-macos${MIN_MACOS}" -o "$TMP/$ARCH" Sleepless.swift -framework AppKit -framework IOKit -framework ServiceManagement
done
lipo -create "$TMP/arm64" "$TMP/x86_64" -output "$BIN"

echo "Signing (Developer ID)..."
codesign --force --options runtime --timestamp --entitlements Sleepless.entitlements --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

echo "Notarizing..."
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$TMP/upload.zip"
xcrun notarytool submit "$TMP/upload.zip" --keychain-profile slooops-notary --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"

ditto -c -k --keepParent "$APP" "$ZIP"
echo "Built $ZIP"
