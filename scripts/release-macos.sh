#!/usr/bin/env bash
# Builds Burnrate.app (Release, universal), signs it with Developer ID, has Apple notarize it and
# packages it as a DMG in dist/.
#
#   ./scripts/release-macos.sh             test, build, sign, notarize, DMG
#   ./scripts/release-macos.sh --resume    pick up a build Apple was still checking
#   ./scripts/release-macos.sh --adhoc     local build only: ad-hoc signed, not for other Macs
#   add --install to also replace /Applications/Burnrate.app and relaunch it
#
# Signing and notarization use the account in Xcode > Settings > Accounts. The Developer ID
# certificate is managed by Apple (cloud signing), so there is no key or password on this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
VERSION="$(sed -n 's/^    MARKETING_VERSION: //p' app/project.yml)"
BUILD_DIR="$ROOT/app/build"
ARCHIVE="$BUILD_DIR/Burnrate-$VERSION.xcarchive"
RELEASE="$BUILD_DIR/Release"
APP="$RELEASE/Burnrate.app"
DMG="$ROOT/dist/Burnrate-$VERSION.dmg"
NOTARY_WAIT_MIN=30

MODE=notarized INSTALL=
for arg in "$@"; do
  case "$arg" in
    --resume) MODE=resume ;;
    --adhoc) MODE=adhoc ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg"; exit 2 ;;
  esac
done

run_tests() {
  echo "==> Checking string catalogs, testing core, UsageKit and MacMonitor"
  python3 scripts/l10n.py --check
  local pids=() pid
  (cd core && go test ./... >/dev/null) & pids+=($!)
  (cd app/Packages/UsageKit && swift test --quiet) & pids+=($!)
  (cd app/Packages/MacMonitor && swift test --quiet) & pids+=($!)
  for pid in "${pids[@]}"; do wait "$pid"; done
}

archive() {
  echo "==> Building Burnrate $VERSION (Release, arm64 + x86_64)"
  (cd app && xcodegen generate --quiet)
  rm -rf "$ARCHIVE"
  xcodebuild archive -project app/Burnrate.xcodeproj -scheme Burnrate -configuration Release \
    -derivedDataPath "$BUILD_DIR/DerivedData" -archivePath "$ARCHIVE" \
    -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet
}

upload() {
  echo "==> Signing with Developer ID and uploading to Apple's notary service"
  local options="$BUILD_DIR/notarize.plist" log="$BUILD_DIR/notarize.log"
  sed 's#</dict>#<key>destination</key><string>upload</string></dict>#' app/ExportOptions-DeveloperID.plist >"$options"
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$options" \
    -exportPath "$BUILD_DIR/upload" -allowProvisioningUpdates >"$log" 2>&1 ||
    { grep -i error "$log"; echo "Upload failed: $log"; exit 1; }
}

# Exports the notarized app, with Apple's ticket stapled to it, once the check is done.
wait_for_ticket() {
  echo "==> Waiting for Apple (up to $NOTARY_WAIT_MIN min)"
  local log="$BUILD_DIR/notarized.log" deadline=$((SECONDS + NOTARY_WAIT_MIN * 60))
  rm -rf "$RELEASE"
  until xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$RELEASE" >"$log" 2>&1; do
    grep -q "is processing" "$log" || { grep -i error "$log"; echo "Notarization failed: $log"; exit 1; }
    ((SECONDS < deadline)) || { echo "Apple is still checking. Later: $0 --resume"; exit 3; }
    sleep 20
  done
  xcrun stapler validate -q "$APP"
  spctl --assess --type execute "$APP"
}

case "$MODE" in
  notarized) run_tests; archive; upload; wait_for_ticket ;;
  resume) [[ -d "$ARCHIVE" ]] || { echo "nothing to resume: $ARCHIVE is missing"; exit 1; }; wait_for_ticket ;;
  adhoc) run_tests; archive; rm -rf "$RELEASE"; mkdir -p "$RELEASE"; cp -R "$ARCHIVE/Products/Applications/Burnrate.app" "$RELEASE/" ;;
esac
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

if [[ -n "$INSTALL" ]]; then
  echo "==> Installing to /Applications"
  pkill -x "Burnrate" 2>/dev/null || true
  sleep 1
  rm -rf "/Applications/Burnrate.app"
  cp -R "$APP" /Applications/
  open "/Applications/Burnrate.app"
fi
echo "Done."
