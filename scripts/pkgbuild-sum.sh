#!/usr/bin/env bash
# Writes the sha256 of the GitHub tag tarball into the Arch PKGBUILD. Run after the tag is pushed:
#   ./scripts/pkgbuild-sum.sh
set -euo pipefail
cd "$(dirname "$0")/.."
PKGBUILD=linux/packaging/arch/PKGBUILD
VERSION="$(sed -n 's/^pkgver=//p' "$PKGBUILD")"
URL="https://github.com/kutluhangil/Burnrate/archive/refs/tags/v$VERSION.tar.gz"
SUM="$(curl -fsSL "$URL" | shasum -a 256 | cut -d' ' -f1)"
sed -i '' "s/^sha256sums=.*/sha256sums=('$SUM')/" "$PKGBUILD"
echo "v$VERSION: $SUM"
