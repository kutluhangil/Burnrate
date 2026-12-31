#!/usr/bin/env bash
# Builds Burnrate Lite, the sandboxed App Store edition, checks it against the store's rules and
# writes the signed installer package to app/build/appstore/.
#   ./scripts/appstore-lite.sh            archive, check, sign (nothing is uploaded)
#   ./scripts/appstore-lite.sh --check <app>   only the checks, on a built app
#   ./scripts/appstore-lite.sh --upload   send that archive to App Store Connect (its record must exist)
# Needs the Apple account in Xcode › Settings › Accounts. Raise CURRENT_PROJECT_VERSION of BurnrateLite
# in app/project.yml before every upload.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=app/build/appstore
ARCHIVE="$OUT/BurnrateLite.xcarchive"
APP="$ARCHIVE/Products/Applications/Burnrate Lite.app"
OPTIONS=app/ExportOptions-AppStore.plist
GROUP=524A9HK5YP.io.github.kutluhangil.BurnrateLite

fail() { echo "error: $*" >&2; exit 1; }

export_archive() { # options plist, output folder
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$1" -exportPath "$2" \
    -allowProvisioningUpdates >"$OUT/export.log" 2>&1 || { grep -i error "$OUT/export.log" | sort -u; fail "export: $OUT/export.log"; }
}

# Entitlements of a signed file as "key" => value lines.
entitlements() { codesign -d --entitlements - --xml "$1" 2>/dev/null | plutil -p -; }

check_app() { # app bundle
  local app="$1" binary="$1/Contents/MacOS/Burnrate Lite" core="$1/Contents/MacOS/burnrate-lite-core" file word
  local widget="$1/Contents/PlugIns/Burnrate Lite Widget.appex"
  codesign --verify --deep --strict "$app"
  entitlements "$app" | grep -q '"com.apple.security.app-sandbox" => true' || fail "the app is not sandboxed"
  entitlements "$widget" | grep -q '"com.apple.security.app-sandbox" => true' || fail "the widget is not sandboxed"
  for file in "$app" "$widget"; do
    entitlements "$file" | grep -qF "$GROUP" || fail "${file##*/} lacks the shared folder $GROUP"
  done
  entitlements "$core" | grep -q '"com.apple.security.inherit" => true' || fail "the core does not inherit the sandbox"
  [[ "$(entitlements "$core" | grep -c '=>')" == 2 ]] || fail "an inheriting helper may hold only app-sandbox and inherit"
  for file in "$binary" "$core" "$widget/Contents/MacOS/Burnrate Lite Widget"; do
    [[ "$(lipo -archs "$file" | wc -w)" -eq 2 ]] || fail "$file is not universal"
    # Private API, subscription sign-ins, other programs and self-updates belong to the full app only.
    # Through a file: `strings | grep -q` under pipefail would report a match as a failure to match.
    strings -a "$file" >"$OUT/strings.txt"
    for word in IOReport AppleSMC IOHIDEventSystem api.anthropic.com chatgpt.com auth.json oauth_creds \
      api.github.com settings.json "system df"; do
      if grep -qF -- "$word" "$OUT/strings.txt"; then fail "\"$word\" found in ${file##*/}"; fi
    done
  done
  for file in "$app" "$widget"; do
    [[ -f "$file/Contents/Resources/PrivacyInfo.xcprivacy" ]] || fail "${file##*/}: the privacy manifest is missing"
  done
  [[ -s "$app/Contents/Resources/core.txt" ]] || fail "the open source licences are missing"
  # App Store Connect refuses files that still carry the mark of a download.
  if xattr -lr "$app" | grep -q com.apple.quarantine; then fail "a file has the quarantine attribute"; fi
  [[ -z "$(find "$app" -iname '*logo*' -o -iname '*mascot*')" ]] || fail "another company's logo is in the bundle"
}

if [[ "${1:-}" == --upload ]]; then
  [[ -d "$ARCHIVE" ]] || fail "run $0 first: $ARCHIVE is missing"
  sed 's#</dict>#<key>destination</key><string>upload</string></dict>#' "$OPTIONS" >"$OUT/upload.plist"
  export_archive "$OUT/upload.plist" "$OUT/upload"
  echo "Uploaded; App Store Connect lists the build once it is processed."
  exit
fi
if [[ "${1:-}" == --check ]]; then mkdir -p "$OUT"; check_app "$2"; echo "ok"; exit; fi
[[ $# -eq 0 ]] || fail "unknown option: $1"

echo "==> Building Burnrate Lite (Release, arm64 + x86_64)"
rm -rf "$OUT" && mkdir -p "$OUT"
python3 scripts/l10n.py --check
python3 scripts/licenses.py --check
(cd core && go run golang.org/x/vuln/cmd/govulncheck@latest ./cmd/burnrate-lite-core) || fail "a known vulnerability is in the core"
(cd app && xcodegen generate --quiet)
xcodebuild archive -project app/Burnrate.xcodeproj -scheme BurnrateLite -configuration Release \
  -derivedDataPath app/build/DerivedData -archivePath "$ARCHIVE" -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO -quiet
echo "==> Checking the archive"
check_app "$APP"

echo "==> Signing for the App Store"
export_archive "$OPTIONS" "$OUT"
PKG="$OUT/Burnrate Lite.pkg"
pkgutil --check-signature "$PKG" | sed -n 2,3p
rm -rf "$OUT/unpacked"
pkgutil --expand-full "$PKG" "$OUT/unpacked"
check_app "$(find "$OUT/unpacked" -name 'Burnrate Lite.app' -maxdepth 4 | head -1)"
rm -rf "$OUT/unpacked"
echo "Ready: $PKG"
