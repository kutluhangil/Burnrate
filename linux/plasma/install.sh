#!/bin/sh
# Installs or uninstalls the UsageAI Bar KDE Plasma 6 applet and bridge in ~/.local.
set -eu

here=$(cd "$(dirname "$0")" && pwd)
linux_dir=$(cd "$here/.." && pwd)
applet="$here/io.github.kutluhangil.UsageAIBar"
pkg_id=io.github.kutluhangil.UsageAIBar
bin_dir="${HOME}/.local/bin"
bridge="${bin_dir}/usageai-plasma-bridge"

if [ "${1:-}" = "--uninstall" ]; then
  kpackagetool6 -t Plasma/Applet --remove "$pkg_id" 2>/dev/null || true
  rm -f "$bridge"
  echo "Removed $pkg_id and $bridge"
  exit 0
fi

command -v kpackagetool6 >/dev/null || { echo "error: kpackagetool6 is required (KDE Plasma 6)" >&2; exit 1; }

mkdir -p "$bin_dir"
cat > "$bridge" <<WRAP
#!/usr/bin/python3
import sys

sys.path.insert(0, "$linux_dir")
from usageai_bar.plasma_bridge import main

sys.exit(main())
WRAP
chmod 755 "$bridge"

if kpackagetool6 -t Plasma/Applet --show "$pkg_id" >/dev/null 2>&1; then
  kpackagetool6 -t Plasma/Applet --upgrade "$applet"
else
  kpackagetool6 -t Plasma/Applet --install "$applet"
fi

echo "Installed $pkg_id. Add 'UsageAI Bar' to a Plasma panel (or test with: plasmawindowed $pkg_id)."
