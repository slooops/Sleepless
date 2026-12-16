#!/bin/bash
# Build Sleepless.app — self-contained.
# Compiles the binary, assembles a complete bundle (Info.plist + icon),
# then ad-hoc signs it so it runs on ANY Mac without the Gatekeeper
# "damaged / can't be opened" block. Needs only the Xcode Command Line
# Tools (swiftc, codesign); full Xcode is only needed to build in the icon.
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"

APP="build.noindex/Sleepless.app"   # .noindex keeps this copy out of Spotlight, so only the installed one shows up
BUNDLE_ID="com.jasloop.sleepless"
VERSION="1.2"
BUILD="1"      # CFBundleVersion: must go up with every App Store upload, even for the same VERSION
MIN_MACOS="13.0"

echo "Compiling Sleepless..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Compile straight into the bundle so no stray binary is left in the repo.
swiftc -O -target "$(uname -m)-apple-macos${MIN_MACOS}" -o "$APP/Contents/MacOS/Sleepless" Sleepless.swift -framework AppKit -framework IOKit -framework ServiceManagement

# --- App icon: compile Sleepless.icon (Icon Composer) — needs full Xcode, skipped otherwise ---
ICON_KEY=""
if xcrun --find actool >/dev/null 2>&1; then
  echo "Building app icon..."
  xcrun actool "$DIR/Sleepless.icon" --compile "$DIR/$APP/Contents/Resources" --platform macosx \
    --minimum-deployment-target "$MIN_MACOS" --app-icon Sleepless \
    --output-partial-info-plist "$(mktemp)" >/dev/null
  ICON_KEY="    <key>CFBundleIconFile</key>
    <string>Sleepless</string>
    <key>CFBundleIconName</key>
    <string>Sleepless</string>
"
else
  echo "Skipping app icon (full Xcode not installed)"
fi

echo "Writing Info.plist..."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Sleepless</string>
    <key>CFBundleDisplayName</key>
    <string>Sleepless</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>Sleepless</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>${MIN_MACOS}</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>ITSAppUsesNonExemptEncryption</key>
    <false/>
${ICON_KEY}</dict>
</plist>
PLIST

# --- Clean xattrs + ad-hoc sign (creates the _CodeSignature seal Gatekeeper needs) ---
echo "Signing (ad-hoc)..."
xattr -cr "$APP"
codesign --force --sign - --entitlements Sleepless.entitlements "$APP"   # sandboxed, as on the App Store
codesign --verify --strict "$APP" && echo "  signature valid"

echo ""
echo "Built $APP  (ad-hoc signed$( [ -n "$ICON_KEY" ] && echo ", with icon" ))"
echo ""
echo "To install:  rm -rf /Applications/Sleepless.app && cp -R $APP /Applications/"
