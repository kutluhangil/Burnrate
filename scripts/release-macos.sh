#!/usr/bin/env bash
# Builds Burnrate.app (Release, universal, ad-hoc signed) and packages it as a DMG in dist/.
#
#   ./scripts/release-macos.sh            build + DMG
#   ./scripts/release-macos.sh --install  also replace /Applications/Burnrate.app and relaunch it
#
# There is no Developer ID yet, so the app is ad-hoc signed. First launch on another Mac:
# right-click the app > Open (or: xattr -dr com.apple.quarantine "/Applications/Burnrate.app").
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
VERSION="$(sed -n 's/^    MARKETING_VERSION: //p' app/project.yml)"
BUILD_DIR="$ROOT/app/build"
APP="$BUILD_DIR/Release/Burnrate.app"
DMG="$ROOT/dist/Burnrate-$VERSION.dmg"

echo "==> Checking string catalogs"
python3 scripts/l10n.py --check

echo "==> Testing core, UsageKit and MacMonitor"
(cd core && go test ./... >/dev/null)
(cd app/Packages/UsageKit && swift test --quiet)
(cd app/Packages/MacMonitor && swift test --quiet)

echo "==> Building Burnrate $VERSION (Release, arm64 + x86_64)"
(cd app && xcodegen generate --quiet)
# Clean product: build-core.sh rewrites the core after Xcode signs, and an incremental build
# would skip re-sealing the app around it.
rm -rf "$BUILD_DIR/Release"
xcodebuild -project app/Burnrate.xcodeproj -scheme Burnrate -configuration Release \
  -derivedDataPath "$BUILD_DIR/DerivedData" CONFIGURATION_BUILD_DIR="$BUILD_DIR/Release" \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet build
codesign --verify --deep --strict "$APP"
echo "    core: $(lipo -archs "$APP/Contents/MacOS/burnrate-core") · app: $(lipo -archs "$APP/Contents/MacOS/Burnrate")"

echo "==> Packaging $DMG"
mkdir -p dist
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
rm -f "$DMG"
BG_1X="$ROOT/docs/design/installer-macos-1x.png"
BG_2X="$ROOT/docs/design/installer-macos.png"
BG_TIFF="$STAGE/background.tiff"
if command -v uv >/dev/null && [[ -f "$BG_1X" && -f "$BG_2X" ]]; then
  tiffutil -cathidpicheck "$BG_1X" "$BG_2X" -out "$BG_TIFF"
  uv run --quiet --with dmgbuild dmgbuild -s "$ROOT/scripts/dmg-settings.py" \
    -D app="$APP" \
    -D background="$BG_TIFF" \
    -D icon="$APP/Contents/Resources/AppIcon.icns" \
    "Burnrate $VERSION" "$DMG"
else
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "Burnrate $VERSION" -srcfolder "$STAGE" -format UDZO "$DMG"
fi
(cd dist && shasum -a 256 "${DMG##*/}" | tee "${DMG##*/}.sha256")

if [[ "${1:-}" == "--install" ]]; then
  echo "==> Installing to /Applications"
  pkill -x "Burnrate" 2>/dev/null || true
  sleep 1
  rm -rf "/Applications/Burnrate.app"
  cp -R "$APP" /Applications/
  open "/Applications/Burnrate.app"
fi
echo "Done."
