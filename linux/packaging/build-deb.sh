#!/bin/sh
# Builds burnrate_<version>_<arch>.deb from linux/ and a burnrate-core binary into <out dir>.
#   linux/packaging/build-deb.sh 0.1.0 amd64 core/bin/burnrate-core-linux-amd64 dist/linux
# The Python app is the same on every architecture; only the bundled core differs.
set -eu
version=$1
arch=$2
core=$3
out=$4
here=$(cd "$(dirname "$0")/.." && pwd)
stage=$(mktemp -d)
pkg=burnrate
id=io.github.kutluhangil.Burnrate

mkdir -p "$stage/DEBIAN" "$stage/usr/bin" "$stage/usr/lib/$pkg" "$stage/usr/share/applications" \
         "$stage/usr/share/metainfo" "$stage/usr/share/doc/$pkg"
cp -R "$here/burnrate" "$stage/usr/lib/$pkg/"
find "$stage/usr/lib/$pkg" -name __pycache__ -prune -exec rm -rf {} +
sed -i "s/^__version__ = .*/__version__ = \"$version\"/" "$stage/usr/lib/$pkg/burnrate/__init__.py"
install -m 755 "$core" "$stage/usr/lib/$pkg/burnrate-core"
install -m 755 "$here/bin/burnrate" "$stage/usr/bin/burnrate"
ln -s "../lib/$pkg/burnrate-core" "$stage/usr/bin/burnrate-core"
install -m 644 "$here/data/$id.desktop" "$stage/usr/share/applications/"
install -m 644 "$here/data/$id.metainfo.xml" "$stage/usr/share/metainfo/"
for s in 48 64 128 256 512; do
  mkdir -p "$stage/usr/share/icons/hicolor/${s}x${s}/apps"
  install -m 644 "$here/data/icons/$s.png" "$stage/usr/share/icons/hicolor/${s}x${s}/apps/$id.png"
done
install -m 644 "$here/../licenses/core.txt" "$stage/usr/share/doc/$pkg/THIRD-PARTY"
cat > "$stage/usr/share/doc/$pkg/copyright" <<COPY
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: Burnrate
Source: https://github.com/kutluhangil/Burnrate

Files: *
Copyright: 2026 Kutluhan Gül
License: MIT
COPY
size=$(du -sk "$stage/usr" | cut -f1)
cat > "$stage/DEBIAN/control" <<CTRL
Package: $pkg
Version: $version
Section: devel
Priority: optional
Architecture: $arch
Installed-Size: $size
Depends: python3 (>= 3.10), python3-gi (>= 3.42), python3-gi-cairo, gir1.2-gtk-4.0 (>= 4.12), gir1.2-adw-1 (>= 1.5)
Recommends: gnome-shell-extension-appindicator | plasma-workspace, gnome-session-canberra
Maintainer: Kutluhan Gül <noreply@github.com>
Homepage: https://github.com/kutluhangil/Burnrate
Description: AI token usage, cost and time in the top bar
 Reads the local logs of Claude Code, Codex, Antigravity and Gemini CLI and
 shows tokens, API-equivalent cost and active time per day, week, month and
 year. A pixel robot in the tray walks while an AI is working. GTK 4 and
 libadwaita; nothing leaves the computer except an optional price list.
CTRL
cat > "$stage/DEBIAN/postinst" <<'POST'
#!/bin/sh
set -e
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q /usr/share/icons/hicolor || true
command -v update-desktop-database >/dev/null && update-desktop-database -q /usr/share/applications || true
POST
chmod 755 "$stage/DEBIAN/postinst"
mkdir -p "$out"
dpkg-deb --root-owner-group --build "$stage" "$out/${pkg}_${version}_${arch}.deb"
rm -rf "$stage"
