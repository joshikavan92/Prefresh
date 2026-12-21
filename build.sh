#!/bin/zsh
# Builds and signs Prefresh.app (universal). --install copies it to /Applications and relaunches.
set -euo pipefail
cd "${0:A:h}"
VERSION=$(<VERSION)
BUILD_NUM=$(git rev-list --count HEAD 2>/dev/null || echo 1)
APP="build/Prefresh.app"
IDENTITY="${IDENTITY:-EB27DB66E5A04BBBDDB5ABEFD6C143680F6C9B10}"   # Developer ID Application (L9GM633593)

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos14.0 -parse-as-library \
    Sources/*.swift -o build/Prefresh-$arch
done
lipo -create build/Prefresh-arm64 build/Prefresh-x86_64 -output "$APP/Contents/MacOS/Prefresh"

cp Resources/Info.plist "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD_NUM" "$APP/Contents/Info.plist"
cp Resources/prefresh "$APP/Contents/Resources/"
mkdir -p build/iconbuild && cp scripts/make_icon.swift build/iconbuild/main.swift
swiftc -O build/iconbuild/main.swift Sources/IconArt.swift -o build/iconbuild/make_icon
build/iconbuild/make_icon build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --timestamp --entitlements Resources/entitlements.plist \
  --sign "$IDENTITY" "$APP"
codesign --verify --strict --verbose=1 "$APP"
echo "Built $APP $VERSION ($BUILD_NUM)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Prefresh || true
  rm -rf "/Applications/Prefresh.app"
  ditto "$APP" "/Applications/Prefresh.app"
  open "/Applications/Prefresh.app"
  echo "Installed to /Applications"
fi
