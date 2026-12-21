#!/bin/zsh
# Builds and signs Settings Refresh.app (universal). --install copies it to /Applications and relaunches.
set -euo pipefail
cd "${0:A:h}"
VERSION=$(<VERSION)
BUILD_NUM=$(git rev-list --count HEAD 2>/dev/null || echo 1)
APP="build/Settings Refresh.app"
IDENTITY="${IDENTITY:-EB27DB66E5A04BBBDDB5ABEFD6C143680F6C9B10}"   # Developer ID Application (L9GM633593)

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos14.0 -parse-as-library \
    Sources/*.swift -o build/SettingsRefresh-$arch
done
lipo -create build/SettingsRefresh-arm64 build/SettingsRefresh-x86_64 -output "$APP/Contents/MacOS/SettingsRefresh"

cp Resources/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD_NUM" "$APP/Contents/Info.plist"
cp Resources/settings-refresh "$APP/Contents/Resources/"
swift scripts/make_icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --timestamp --entitlements Resources/entitlements.plist \
  --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"
echo "Built $APP $VERSION ($BUILD_NUM)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x SettingsRefresh || true
  rm -rf "/Applications/Settings Refresh.app"
  ditto "$APP" "/Applications/Settings Refresh.app"
  open "/Applications/Settings Refresh.app"
  echo "Installed to /Applications"
fi
