#!/bin/bash
# Build Sleepless.pkg for the Mac App Store: universal, sandboxed, signed for App Store distribution.
# Upload the result with Apple's Transporter app. Needs, once:
#   - "Apple Distribution" and "Mac Installer Distribution" certificates in the login keychain
#   - a Mac App Store provisioning profile for com.jasloop.sleepless, saved as AppStore/Sleepless.provisionprofile
# Bump BUILD in build.sh before every upload.
set -euo pipefail

cd "$(dirname "$0")"

TEAM="B928V37KFD"
APP_IDENTITY="Apple Distribution: Jacob Sloop ($TEAM)"
INSTALLER_IDENTITY="3rd Party Mac Developer Installer: Jacob Sloop ($TEAM)"   # the "Mac Installer Distribution" certificate
PROFILE="AppStore/Sleepless.provisionprofile"

for ID in "$APP_IDENTITY" "$INSTALLER_IDENTITY"; do
  security find-identity -v | grep -qF "\"$ID\"" || { echo "Missing certificate: $ID" >&2; exit 1; }
done
[ -f "$PROFILE" ] || { echo "Missing provisioning profile: $PROFILE" >&2; exit 1; }

./build.sh

APP="build.noindex/Sleepless.app"
PKG="build.noindex/Sleepless.pkg"
BIN="$APP/Contents/MacOS/Sleepless"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP/Contents/Info.plist")"

echo "Compiling universal binary..."
TMP="$(mktemp -d)"
for ARCH in arm64 x86_64; do
  swiftc -O -target "${ARCH}-apple-macos${MIN_MACOS}" -o "$TMP/$ARCH" Sleepless.swift -framework AppKit -framework IOKit -framework ServiceManagement
done
lipo -create "$TMP/arm64" "$TMP/x86_64" -output "$BIN"

# The App Store wants the app's identity in its entitlements, matching the provisioning profile.
cp Sleepless.entitlements "$TMP/appstore.entitlements"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $TEAM.$BUNDLE_ID" \
  -c "Add :com.apple.developer.team-identifier string $TEAM" "$TMP/appstore.entitlements"

echo "Signing (App Store)..."
cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
codesign --force --sign "$APP_IDENTITY" --entitlements "$TMP/appstore.entitlements" "$APP"
codesign --verify --strict "$APP"

echo "Packaging..."
rm -f "$PKG"
productbuild --component "$APP" /Applications --sign "$INSTALLER_IDENTITY" "$PKG"
pkgutil --check-signature "$PKG" | head -3

echo ""
echo "Built $PKG (version $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist"), build $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist"))"
echo "Upload it with Transporter, then pick the build in App Store Connect."
