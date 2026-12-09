"""dmgbuild settings for Burnrate's illustrated macOS DMG installer.

Invoked headlessly by scripts/release-macos.sh via:
  uv run --with dmgbuild dmgbuild -s scripts/dmg-settings.py \
    -D app="<path/to/Burnrate.app>" \
    -D background="<path/to/background.tiff>" \
    -D icon="<path/to/AppIcon.icns>" \
    "Burnrate <version>" "<out.dmg>"
"""

import os

app = defines["app"]
app_name = os.path.basename(app)

format = "UDZO"
files = [app]
symlinks = {"Applications": "/Applications"}

if defines.get("icon") and os.path.isfile(defines["icon"]):
    icon = defines["icon"]

background = defines["background"]
window_rect = ((240, 180), (660, 440))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 112
hide_extension = [app_name]
text_size = 13
icon_locations = {
    app_name: (185, 222),
    "Applications": (475, 222),
}
