#!/bin/zsh
# Builds the app, wraps it in a signed + notarized installer pkg: dist/SettingsRefresh-<version>.pkg
#   payload: /Applications/Settings Refresh.app, /Library/LaunchAgents/com.kavanjoshi.SettingsRefresh.plist
#   postinstall: /usr/local/bin/settings-refresh symlink, starts the app for the logged-in user
# Notarization needs ~/.safepass/asc.env + the matching AuthKey .p8 (same as Luma). SKIP_NOTARIZE=1 to skip.
set -euo pipefail
cd "${0:A:h}"
VERSION=$(<VERSION)
INSTALLER_ID="${INSTALLER_ID:-96D947032C61DB0B352EEF318746D05C46A58432}"   # Developer ID Installer (L9GM633593)
PKG="dist/SettingsRefresh-$VERSION.pkg"

./build.sh
rm -rf build/pkgroot && mkdir -p build/pkgroot/Applications build/pkgroot/Library/LaunchAgents dist
ditto "build/Settings Refresh.app" "build/pkgroot/Applications/Settings Refresh.app"
cp Resources/com.kavanjoshi.SettingsRefresh.plist build/pkgroot/Library/LaunchAgents/
chmod 644 build/pkgroot/Library/LaunchAgents/*.plist

pkgbuild --analyze --root build/pkgroot build/component.plist >/dev/null
/usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" build/component.plist
pkgbuild --root build/pkgroot --component-plist build/component.plist --scripts scripts/pkg \
  --identifier com.kavanjoshi.SettingsRefresh.pkg --version "$VERSION" --install-location / \
  --sign "$INSTALLER_ID" --timestamp "$PKG"

if [[ -z "${SKIP_NOTARIZE:-}" ]]; then
  source ~/.safepass/asc.env
  xcrun notarytool submit "$PKG" --key ~/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8 \
    --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID" --wait
  xcrun stapler staple "$PKG"
fi
pkgutil --check-signature "$PKG" | head -4
spctl -a -vv -t install "$PKG" 2>&1 || true
shasum -a 256 "$PKG"
