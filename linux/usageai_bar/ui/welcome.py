"""First-run GNOME/libadwaita setup welcome window with custom gouache artwork."""

from __future__ import annotations

from pathlib import Path

from gi.repository import Adw, Gtk

from .. import APP_ID, __version__, autostart
from ..config import Preferences
from ..i18n import _


def asset_path(name: str) -> Path | None:
    """Finds a bundled artwork file in the installed package or repo checkout."""
    here = Path(__file__).resolve()
    for candidate in (
        here.parents[1] / "assets" / name,
        here.parents[2] / "data" / name,
    ):
        if candidate.is_file():
            return candidate
    return None


class WelcomeWindow(Adw.Window):
    """Native libadwaita welcome and setup screen shown on first launch or via --welcome."""

    def __init__(self, app, prefs: Preferences, tray_available: bool, on_done):
        super().__init__(
            application=app,
            title="UsageAI Bar",
            default_width=500,
            default_height=560,
            resizable=False,
            css_classes=["ember", "welcome-window"],
        )
        self.prefs = prefs
        self._on_done = on_done

        header = Adw.HeaderBar(show_title=False)
        body = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=16,
            margin_start=24,
            margin_end=24,
            margin_top=2,
            margin_bottom=24,
        )

        # Illustrated pastel-paper hero banner with floating Token Totem icon
        hero_frame = Gtk.Box(css_classes=["welcome-hero"])
        hero_frame.set_size_request(-1, 212)
        hero_frame.set_overflow(Gtk.Overflow.HIDDEN)

        overlay = Gtk.Overlay(hexpand=True, vexpand=True)
        banner = asset_path("installer-linux.png")
        if banner is not None:
            pic = Gtk.Picture.new_for_filename(str(banner))
            pic.set_content_fit(Gtk.ContentFit.COVER)
            pic.set_can_shrink(True)
            pic.set_hexpand(True)
            pic.set_vexpand(True)
            overlay.set_child(pic)

        icon_file = asset_path("icon-256.png")
        if icon_file is not None:
            icon = Gtk.Picture.new_for_filename(str(icon_file))
            icon.set_content_fit(Gtk.ContentFit.CONTAIN)
            icon.set_size_request(92, 92)
        else:
            icon = Gtk.Image(icon_name=APP_ID, pixel_size=88)
        icon.set_halign(Gtk.Align.CENTER)
        icon.set_valign(Gtk.Align.CENTER)
        icon.add_css_class("welcome-icon")
        overlay.add_overlay(icon)
        hero_frame.append(overlay)
        body.append(hero_frame)

        # Title + version chip + concise subtitle
        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, halign=Gtk.Align.CENTER)
        heading_row = Gtk.Box(spacing=8, halign=Gtk.Align.CENTER)
        heading_row.append(Gtk.Label(label="UsageAI Bar", css_classes=["title-1"]))
        heading_row.append(Gtk.Label(label=f"v{__version__}", css_classes=["chip", "numeric"], valign=Gtk.Align.CENTER))
        title_box.append(heading_row)

        subtitle = Gtk.Label(
            label=_("Track Claude Code, Codex, Antigravity and Gemini CLI locally from your top bar."),
            wrap=True,
            justify=Gtk.Justification.CENTER,
            max_width_chars=44,
            css_classes=["dim-label"],
        )
        title_box.append(subtitle)
        body.append(title_box)

        # Native Adwaita setup options
        group = Adw.PreferencesGroup()
        self.autostart_row = Adw.SwitchRow(
            title=_("Launch at login"),
            subtitle=_("Start quietly in the top bar when you sign in."),
            active=autostart.enabled(),
        )
        self.autostart_row.connect("notify::active", lambda r, _p: autostart.set_enabled(r.get_active()))
        group.add(self.autostart_row)

        self.tray_row = Adw.ActionRow(title=_("Top bar tray"))
        self._tray_icon = Gtk.Image()
        self.tray_row.add_suffix(self._tray_icon)
        self.set_tray_available(tray_available)
        group.add(self.tray_row)
        body.append(group)

        privacy = Gtk.Label(
            label=_("Only token counts and timestamps are read, never prompts or replies."),
            wrap=True,
            justify=Gtk.Justification.CENTER,
            css_classes=["caption", "dim-label"],
        )
        body.append(privacy)

        self.start_button = Gtk.Button(
            label=_("Get started"),
            halign=Gtk.Align.CENTER,
            css_classes=["suggested-action", "pill"],
        )
        self.start_button.set_size_request(200, 42)
        self.start_button.connect("clicked", lambda _b: self.finish())
        body.append(self.start_button)

        view = Adw.ToolbarView(content=body)
        view.add_top_bar(header)
        self.set_content(view)
        self.set_default_widget(self.start_button)

    def set_tray_available(self, tray_available: bool) -> None:
        if tray_available:
            self.tray_row.set_subtitle(_("Ready — click the pixel character anytime."))
            self.tray_row.remove_css_class("status-accent")
            self.tray_row.add_css_class("status-ok")
            self._tray_icon.set_from_icon_name("emblem-ok-symbolic")
        else:
            self.tray_row.set_subtitle(_("Install the AppIndicator extension on GNOME for the tray icon."))
            self.tray_row.remove_css_class("status-ok")
            self.tray_row.add_css_class("status-accent")
            self._tray_icon.set_from_icon_name("dialog-information-symbolic")

    def finish(self) -> None:
        self.prefs.onboarding_done = True
        self.prefs.save()
        cb = self._on_done
        self._on_done = None
        self.close()
        if cb:
            cb()
