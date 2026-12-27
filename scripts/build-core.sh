#!/usr/bin/env bash
# Builds burnrate-core for the app bundle. Xcode runs this as a build phase; it can also
# be run by hand: scripts/build-core.sh <output-path> [arch ...]
#
# Inside Xcode the output is the app's Contents/MacOS/burnrate-core, built for every arch
# in $ARCHS and signed with the app's identity (ad-hoc "-" by default, hardened runtime).
# With `lite` as the only argument it builds Burnrate Lite's core instead, which joins the app's sandbox.
set -euo pipefail
cd "$(dirname "$0")/../core"
export PATH="$PATH:/opt/homebrew/bin:/usr/local/go/bin:/usr/local/bin:$HOME/go/bin"
command -v go >/dev/null || { echo "error: Go is required to build burnrate-core (brew install go)"; exit 1; }

NAME=burnrate-core
SIGN=(--identifier io.github.kutluhangil.Burnrate.core)
if [[ "${1:-}" == lite ]]; then
  shift
  NAME=burnrate-lite-core
  SIGN=(--identifier io.github.kutluhangil.BurnrateLite.core --entitlements "$PWD/../app/Lite/LiteCore.entitlements")
fi
OUT="${1:-${TARGET_BUILD_DIR:?}/${EXECUTABLE_FOLDER_PATH:?}/$NAME}"
shift || true
ARCH_LIST=("$@")
[[ ${#ARCH_LIST[@]} -eq 0 ]] && read -r -a ARCH_LIST <<< "${ARCHS:-$(uname -m)}"
VERSION="${MARKETING_VERSION:-dev}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
slices=()
for arch in "${ARCH_LIST[@]}"; do
  goarch="$arch"; [[ "$arch" == "x86_64" ]] && goarch="amd64"
  CGO_ENABLED=0 GOOS=darwin GOARCH="$goarch" go build -trimpath \
    -ldflags "-s -w -X main.version=$VERSION" -o "$TMP/core-$arch" "./cmd/$NAME"
  slices+=("$TMP/core-$arch")
done
mkdir -p "$(dirname "$OUT")"
if [[ ${#slices[@]} -gt 1 ]]; then lipo -create "${slices[@]}" -output "$OUT"; else cp "${slices[0]}" "$OUT"; fi
codesign --force --options runtime "${SIGN[@]}" --sign "${EXPANDED_CODE_SIGN_IDENTITY:-${CODE_SIGN_IDENTITY:--}}" "$OUT"
echo "built $OUT (${ARCH_LIST[*]}, $VERSION)"
