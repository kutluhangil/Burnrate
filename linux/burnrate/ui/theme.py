"""DotTiles: a sand window with soft colour blooms, black glass tiles and dot-matrix numerals, the
same look as the macOS and Windows apps. The title bar and window buttons stay GNOME's own."""

from __future__ import annotations

from gi.repository import Adw, Gtk

TRACK = (1.0, 1.0, 1.0, 0.14)
OVER = (1.0, 0.353, 0.431)        # #ff5a6e
LIVE = (0.310, 0.765, 0.820)      # #4fc3d1
WARN = (1.0, 0.753, 0.412)        # #ffc069
OK = (0.435, 0.878, 0.659)        # #6fe0a8

_GROUND = """
    radial-gradient(circle at 8% 4%, rgba(30, 138, 156, 0.62), rgba(30, 138, 156, 0) 46%),
    radial-gradient(circle at 96% 34%, rgba(232, 36, 148, 0.46), rgba(232, 36, 148, 0) 42%),
    radial-gradient(circle at 6% 62%, rgba(200, 196, 52, 0.58), rgba(200, 196, 52, 0) 44%),
    radial-gradient(circle at 94% 92%, rgba(238, 132, 64, 0.56), rgba(238, 132, 64, 0) 44%),
    #efe4d4"""

CSS = f"""
@define-color sand_ink #1d1813;
@define-color sand_ink2 #5a4d40;
@define-color glass rgba(10, 10, 12, 0.84);
@define-color over #ff5a6e;
@define-color live #4fc3d1;
@define-color accent_bg_color #1e8a9c;
@define-color accent_color #1e8a9c;

window.dottiles, .dottiles-ground {{ background: {_GROUND}; color: @sand_ink; }}
window.dottiles headerbar, .dottiles-ground headerbar {{
  background: transparent; box-shadow: none; min-height: 40px; color: @sand_ink;
}}
window.dottiles headerbar .title {{ font-weight: 700; }}
.num {{ font-feature-settings: "tnum"; }}
window.dottiles.popup {{ background: none; box-shadow: none; }}
window.dottiles.popup .popup-frame {{ background: {_GROUND}; color: @sand_ink; border-radius: 16px;
                                     border: 1px solid rgba(29, 24, 19, 0.18); }}

/* Tiles */
.tile {{ background-color: @glass; border-radius: 18px; padding: 14px; color: white;
        box-shadow: 0 6px 18px -10px rgba(70, 35, 10, 0.45); }}
.tile.click:hover {{ background-color: rgba(10, 10, 12, 0.9); }}
.tile .label {{ color: rgba(255, 255, 255, 0.54); font-size: 11px; font-weight: 600; }}
.tile .foot, .tile .note {{ color: rgba(255, 255, 255, 0.54); font-size: 11px; }}
.tile .foot.scanning {{ color: @live; }}
.tile .name {{ font-weight: 600; font-size: 12px; }}
.tile .val {{ font-weight: 700; font-size: 12px; font-feature-settings: "tnum"; }}
.tile .sub {{ color: rgba(255, 255, 255, 0.54); font-size: 11px; font-feature-settings: "tnum"; }}
.tile .say {{ font-size: 15px; font-weight: 700; }}
.tile .pace {{ color: rgba(255, 255, 255, 0.54); font-size: 11px; }}
.tile .warn {{ color: #ffc069; }}
.over {{ color: @over; }}
.tile .stat-label {{ color: rgba(255, 255, 255, 0.54); font-size: 11px; }}
.tile .stat-value {{ font-size: 15px; font-weight: 700; font-feature-settings: "tnum"; }}
.tile .axis {{ color: rgba(255, 255, 255, 0.4); font-size: 10px; }}
.badge {{ padding: 1px 7px; border-radius: 99px; background-color: rgba(255, 255, 255, 0.12);
         font-size: 10px; font-weight: 600; color: rgba(255, 255, 255, 0.8); }}
.badge.live {{ background-color: rgba(79, 195, 209, 0.2); color: @live; }}
.sect {{ color: @sand_ink2; font-size: 11px; font-weight: 600; }}
button.more {{ background: none; box-shadow: none; color: rgba(255, 255, 255, 0.7); font-size: 11px;
              min-height: 0; padding: 4px 0 0 0; }}
button.accent-pill {{ background-color: #1e8a9c; color: white; border-radius: 99px; padding: 2px 12px; }}

/* Header: name, a tiny terminal typing the panel's numbers, the status pill */
.brand {{ font-weight: 800; font-size: 15px; }}
.brand-sub {{ color: @sand_ink2; font-size: 11px; }}
.term {{ background-color: @glass; color: rgba(255, 255, 255, 0.82); border-radius: 10px; padding: 4px 8px;
        font-family: monospace; font-size: 9px; }}
.status {{ background-color: rgba(255, 255, 255, 0.5); border-radius: 99px; padding: 4px 10px;
          font-size: 11px; font-weight: 700; }}

/* Tabs and the period picker: pills on sand */
.tabs, .seg {{ background-color: rgba(255, 255, 255, 0.45); border-radius: 99px; padding: 4px; }}
.tabs button, .seg button {{ border-radius: 99px; min-height: 26px; padding: 0 10px; background: none;
                            box-shadow: none; color: @sand_ink; font-weight: 600; font-size: 12px; }}
.tabs button:hover, .seg button:hover {{ background-color: rgba(255, 255, 255, 0.4); }}
.tabs button:checked, .seg button:checked {{ background-color: @glass; color: white; }}

/* Footer */
.footer {{ color: @sand_ink2; font-size: 11px; }}
.footer button, .footer menubutton > button {{ min-width: 30px; min-height: 30px; border-radius: 99px; padding: 0;
                 background-color: rgba(255, 255, 255, 0.45); color: @sand_ink; box-shadow: none; }}
.footer button:hover {{ background-color: rgba(255, 255, 255, 0.7); }}
.placeholder {{ color: @sand_ink2; }}

/* Settings and welcome: sand behind glass rows */
.dottiles-prefs sheet, .dottiles-prefs navigation-view, .dottiles-prefs toolbarview {{ background: {_GROUND}; color: @sand_ink; }}
.dottiles-prefs preferencespage scrolledwindow, .dottiles-prefs headerbar, .dottiles-prefs viewswitcherbar,
.dottiles-prefs viewswitcher {{ background: transparent; box-shadow: none; }}
.dottiles-prefs .boxed-list, .dottiles-ground .boxed-list {{
  background-color: @glass; color: white; border-radius: 14px; box-shadow: none; border: none;
}}
.dottiles-prefs .boxed-list > row, .dottiles-ground .boxed-list > row {{ color: white; background: none; }}
.dottiles-prefs .boxed-list > row:hover, .dottiles-ground .boxed-list > row:hover {{ background-color: rgba(255, 255, 255, 0.05); }}
.dottiles-prefs .boxed-list .subtitle, .dottiles-ground .boxed-list .subtitle,
.dottiles-prefs .boxed-list .dim-label, .dottiles-ground .boxed-list .dim-label {{ color: rgba(255, 255, 255, 0.54); }}
.dottiles-prefs .boxed-list .ok, .dottiles-ground .boxed-list .ok {{ color: #6fe0a8; }}
.dottiles-prefs .boxed-list .bad, .dottiles-ground .boxed-list .bad {{ color: @over; }}
.dottiles-prefs .boxed-list button.round {{ min-width: 26px; min-height: 26px; padding: 0; border-radius: 99px; }}
.dottiles-prefs .boxed-list button.rm {{ background-color: rgba(255, 90, 110, 0.85); color: white; }}
.dottiles-prefs .boxed-list button.add {{ background-color: rgba(111, 224, 168, 0.85); color: #10241a; }}
.dottiles-prefs .boxed-list row.off {{ opacity: 0.7; }}

.welcome-title {{ font-size: 22px; font-weight: 800; }}
.welcome-text {{ color: @sand_ink2; }}
.hero {{ background-color: @glass; border-radius: 18px; padding: 18px; color: white; }}
.pip {{ min-width: 6px; min-height: 6px; border-radius: 99px; background-color: rgba(29, 24, 19, 0.25); }}
.pip.on {{ background-color: @sand_ink; min-width: 16px; }}
"""


def install(display) -> None:
    provider = Gtk.CssProvider()
    provider.load_from_string(CSS)
    Gtk.StyleContext.add_provider_for_display(display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_LIGHT)


def reduce_motion() -> bool:
    settings = Gtk.Settings.get_default()
    return settings is not None and not settings.get_property("gtk-enable-animations")
