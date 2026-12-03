#!/usr/bin/env bash
# Builds UsageAI Bar.app (Release, universal, ad-hoc signed) and packages it as a DMG in dist/.
#
#   ./scripts/release-macos.sh            build + DMG
#   ./scripts/release-macos.sh --install  also replace /Applications/UsageAI Bar.app and relaunch it
#
# There is no Developer ID yet, so the app is ad-hoc signed. First launch on another Mac:
# right-click the app > Open (or: xattr -dr com.apple.quarantine "/Applications/UsageAI Bar.app").
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
VERSION="$(sed -n 's/^    MARKETING_VERSION: //p' app/project.yml)"
BUILD_DIR="$ROOT/app/build"
APP="$BUILD_DIR/Release/UsageAI Bar.app"
DMG="$ROOT/dist/UsageAI-Bar-$VERSION.dmg"

echo "==> Checking string catalogs"
python3 scripts/l10n.py --check

echo "==> Testing core and UsageKit"
(cd core && go test ./... >/dev/null)
(cd app/Packages/UsageKit && swift test --quiet)

echo "==> Building UsageAI Bar $VERSION (Release, arm64 + x86_64)"
(cd app && xcodegen generate --quiet)
xcodebuild -project app/UsageAIBar.xcodeproj -scheme UsageAIBar -configuration Release \
  -derivedDataPath "$BUILD_DIR/DerivedData" CONFIGURATION_BUILD_DIR="$BUILD_DIR/Release" \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet build
codesign --verify --deep --strict "$APP"
echo "    core: $(lipo -archs "$APP/Contents/MacOS/usageai-core") · app: $(lipo -archs "$APP/Contents/MacOS/UsageAI Bar")"

echo "==> Packaging $DMG"
mkdir -p dist
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "UsageAI Bar $VERSION" -srcfolder "$STAGE" -format UDZO "$DMG"
(cd dist && shasum -a 256 "${DMG##*/}" | tee "${DMG##*/}.sha256")

if [[ "${1:-}" == "--install" ]]; then
  echo "==> Installing to /Applications"
  pkill -x "UsageAI Bar" 2>/dev/null || true
  sleep 1
  rm -rf "/Applications/UsageAI Bar.app"
  cp -R "$APP" /Applications/
  open "/Applications/UsageAI Bar.app"
fi
echo "Done."
