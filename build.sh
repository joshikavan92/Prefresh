#!/bin/zsh
# Builds, signs and (with --install) installs Settings Refresh.app
set -euo pipefail
cd "${0:A:h}"
APP="build/Settings Refresh.app"
IDENTITY="${IDENTITY:-EB27DB66E5A04BBBDDB5ABEFD6C143680F6C9B10}"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 -parse-as-library \
  Sources/*.swift -o build/SettingsRefresh-arm64
swiftc -O -swift-version 5 -target x86_64-apple-macos14.0 -parse-as-library \
  Sources/*.swift -o build/SettingsRefresh-x86_64
lipo -create build/SettingsRefresh-arm64 build/SettingsRefresh-x86_64 -output "$APP/Contents/MacOS/SettingsRefresh"
cp Resources/Info.plist "$APP/Contents/Info.plist"
swift scripts/make_icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --options runtime --timestamp --entitlements Resources/entitlements.plist \
  --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"
if [[ "${1:-}" == "--install" ]]; then
  pkill -x SettingsRefresh || true
  rm -rf "/Applications/Settings Refresh.app"
  ditto "$APP" "/Applications/Settings Refresh.app"
  open "/Applications/Settings Refresh.app"
  echo "Installed to /Applications"
fi
