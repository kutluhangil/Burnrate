#!/usr/bin/env bash
# Cross-builds the Windows app on the Mac: scripts/build-windows.sh <version> [amd64] [arm64]
#
# For each architecture: burnrate-core.exe, "Burnrate.exe" (icon, manifest and version info
# from windows/build), a portable zip and a per-user installer (NSIS), all in dist/windows.
# Needs Go, the wails3 CLI (go install github.com/wailsapp/wails/v3/cmd/wails3@v3.1.0) and
# makensis (brew install makensis).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:/opt/homebrew/bin:/usr/local/go/bin:/usr/local/bin:$HOME/go/bin"
VERSION="${1:?usage: build-windows.sh <version> [amd64] [arm64]}"
shift
ARCHES=("$@")
[[ ${#ARCHES[@]} -eq 0 ]] && ARCHES=(amd64 arm64)
for tool in go wails3 makensis; do
  command -v "$tool" >/dev/null || { echo "error: $tool is required (see the header of this script)"; exit 1; }
done

OUT="$ROOT/dist/windows"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; rm -f "$ROOT"/windows/rsrc_windows_*.syso' EXIT
mkdir -p "$OUT"

# One icon for the exe, the installer and the tray fallback, from the shared 512 px rounded icon.
wails3 generate icons -input "$ROOT/linux/data/icons/512.png" \
  -windowsfilename "$TMP/icon.ico" -macfilename "$TMP/unused.icns" >/dev/null
sed "s/@VERSION@/$VERSION/g" "$ROOT/windows/build/wails.exe.manifest" > "$TMP/app.manifest"
sed "s/@VERSION@/$VERSION/g" "$ROOT/windows/build/info.json" > "$TMP/info.json"

for arch in "${ARCHES[@]}"; do
  stage="$TMP/$arch/Burnrate"
  mkdir -p "$stage"
  (cd "$ROOT/core" && CGO_ENABLED=0 GOOS=windows GOARCH="$arch" go build -trimpath \
    -ldflags "-s -w -X main.version=$VERSION" -o "$stage/burnrate-core.exe" ./cmd/burnrate-core)
  wails3 generate syso -arch "$arch" -icon "$TMP/icon.ico" -manifest "$TMP/app.manifest" \
    -info "$TMP/info.json" -out "$ROOT/windows/rsrc_windows_$arch.syso" >/dev/null
  (cd "$ROOT/windows" && CGO_ENABLED=0 GOOS=windows GOARCH="$arch" go build -trimpath -tags production \
    -ldflags "-s -w -H windowsgui -X main.version=$VERSION" -o "$stage/Burnrate.exe" .)
  rm -f "$ROOT/windows/rsrc_windows_$arch.syso"
  cp "$ROOT/LICENSE" "$stage/LICENSE.txt"
  cp "$ROOT/licenses/windows.txt" "$stage/THIRD-PARTY.txt"
  cp "$TMP/icon.ico" "$TMP/$arch/icon.ico"

  zip_name="Burnrate-$VERSION-windows-$arch.zip"
  (cd "$TMP/$arch" && rm -f "$OUT/$zip_name" && zip -qr "$OUT/$zip_name" "Burnrate")
  cp "$TMP/icon.ico" "$stage/icon.ico"
  makensis -V2 -DVERSION="$VERSION" -DARCH="$arch" -DSRC="$stage" -DBUILD="$ROOT/windows/build" \
    -DOUT="$OUT/Burnrate-$VERSION-windows-$arch-setup.exe" "$ROOT/windows/build/installer.nsi"
  echo "built windows/$arch: $zip_name, Burnrate-$VERSION-windows-$arch-setup.exe"
done
