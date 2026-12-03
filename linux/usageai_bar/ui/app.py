"""Adw.Application: the core process, the tray character and the window."""

from __future__ import annotations

import shutil
import sys
from datetime import datetime

from gi.repository import Adw, Gdk, Gio, GLib, Gtk

from .. import APP_ID, __version__, fmt
from ..config import Preferences
from ..core import CoreProcess, find_core
from ..i18n import _, decimal, set_language
from ..model import LiveSession, Problem, Snapshot, TurnDone
from ..tray import sprites
from ..tray.sni import MenuItem, TrayIcon, separator
from .preferences import PreferencesDialog
from .window import UsageWindow

CSS = """
.usage-tile { padding: 12px; }
"""
TRAY_FPS = 8
HOP_S = 0.6


class State:
    def __init__(self, prefs: Preferences):
        self.prefs = prefs
        self.snapshot: Snapshot | None = None
        self.sessions: list[LiveSession] = []
        self.problems: dict[str, str] = {}
        self.last_update: datetime | None = None

    @property
    def working(self) -> list[LiveSession]:
        return [s for s in self.sessions if s.working]


class UsageApp(Adw.Application):
    def __init__(self, background: bool = False):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.prefs = Preferences.load()
        set_language(self.prefs.language)
        self.state = State(self.prefs)
        self.start_hidden = background
        self.window: UsageWindow | None = None
        self.tray: TrayIcon | None = None
        self.core: CoreProcess | None = None
        self._flags: list[str] | None = None
        self._phase = 0.0
        self._hop_started: float | None = None
        self._anim = 0
        self._lead = "claude"
        self._held = False
        self._menu_sig = None
        self._icon_sig = None

    # Start-up --------------------------------------------------------------

    def do_startup(self):
        Adw.Application.do_startup(self)
        provider = Gtk.CssProvider()
        provider.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), provider,
                                                  Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        for name, handler, accels in (
            ("preferences", lambda *_a: self.show_preferences(), ["<Control>comma"]),
            ("about", lambda *_a: self.show_about(), []),
            ("show", lambda *_a: self.show_window(), []),
            ("quit", lambda *_a: self.quit_app(), ["<Control>q"]),
        ):
            action = Gio.SimpleAction.new(name, None)
            action.connect("activate", handler)
            self.add_action(action)
            if accels:
                self.set_accels_for_action("app." + name, accels)

        self.tray = TrayIcon("UsageAI Bar", self.toggle_window)
        self.tray.on_available = lambda _ok: self._render_tray()
        self.tray.start()
        binary = find_core()
        if binary is None:
            self.state.problems["core"] = _("usageai-core was not found.")
        else:
            self.core = CoreProcess(binary, self.on_event)
            self.apply_flags()
        self._render_tray()

    def do_activate(self):
        if self.start_hidden and self.tray and self.tray.available:
            self.start_hidden = False
            self._hold(True)
            return
        self.start_hidden = False
        self.show_window()

    def do_shutdown(self):
        if self.core:
            self.core.stop()
        if self.tray:
            self.tray.stop()
        Adw.Application.do_shutdown(self)

    def apply_flags(self, extra: list[str] | None = None):
        flags = self.prefs.core_flags()
        if self.core and (extra or flags != self._flags):
            self._flags = flags
            self.core.start(flags + (extra or []))

    # Events ----------------------------------------------------------------

    def on_event(self, event):
        if isinstance(event, Snapshot):
            self.state.snapshot = event
            self.state.last_update = datetime.now()
            if event.scan_state == "ready":
                self.state.problems.pop("core", None)
        elif isinstance(event, list):
            self.state.sessions = event
            if self.state.working:
                self._lead = max(self.state.working, key=lambda s: s.last_event_at).provider
        elif isinstance(event, TurnDone):
            self._turn_finished(event)
        elif isinstance(event, Problem):
            self.state.problems[event.source] = event.message
        if self.window:
            self.window.refresh()
        self._render_tray()
        self._update_animation()

    def _turn_finished(self, done: TurnDone):
        if self.prefs.character != "none":
            self._hop_started = GLib.get_monotonic_time() / 1e6
        play = self.prefs.sound == "every_turn" or (self.prefs.sound == "long_turns" and done.duration_s >= 120)
        if play and shutil.which("canberra-gtk-play"):
            Gio.Subprocess.new(["canberra-gtk-play", "--id=complete"], Gio.SubprocessFlags.STDERR_SILENCE)

    # Tray ------------------------------------------------------------------

    def _hop(self) -> float:
        if self._hop_started is None:
            return 0
        t = (GLib.get_monotonic_time() / 1e6 - self._hop_started) / HOP_S
        if t >= 1:
            self._hop_started = None
            return 0
        return t

    def _menu_text(self) -> str:
        s = self.state.snapshot
        if not s:
            return ""
        today, week = s.periods.get("today"), s.periods.get("week")
        return {
            "today_cost": today and fmt.money(today.cost, decimal()),
            "week_cost": week and fmt.money(week.cost, decimal()),
            "today_tokens": today and fmt.tokens(today.tokens.total, decimal()),
        }.get(self.prefs.menu_text) or ""

    def _render_tray(self):
        if not self.tray:
            return
        working = bool(self.state.working)
        accent = fmt.COLORS.get(self._lead, sprites.INK) if self.prefs.color_by_provider else sprites.INK
        kind = self.prefs.character if self.prefs.character != "none" else "bit"
        hop = self._hop()
        # Bit has four poses per walk cycle; an unchanged pose is not sent over D-Bus again.
        pose = int(self._phase * 4) / 4 if kind == "bit" else self._phase
        sig = (kind, accent, pose, hop, working)
        if sig != self._icon_sig:
            self._icon_sig = sig
            pixmaps = []
            for size in (22, 44):
                surface = sprites.render(kind, pose, hop, working, accent, size)
                pixmaps.append((size, size, sprites.argb_bytes(surface)))
            self.tray.set_icon(pixmaps)
        self.tray.set_label(self._menu_text())
        s = self.state.snapshot
        today = s.periods.get("today") if s else None
        body = _("Today ~{cost}").format(cost=fmt.money(today.cost, decimal())) if today else ""
        if self.state.working:
            w = self.state.working[0]
            body += f"\n{fmt.provider_name(w.provider)} · {w.project}"
        self.tray.set_tooltip("UsageAI Bar", body)
        self._update_menu(body)

    def _update_menu(self, status: str):
        sig = (status, self.window is not None and self.window.get_visible())
        if sig == self._menu_sig:
            return
        self._menu_sig = sig
        items = []
        if status:
            items += [MenuItem(status.split("\n")[0], enabled=False), separator()]
        items += [MenuItem(_("Open UsageAI Bar"), self.show_window, "view-grid-symbolic"),
                  MenuItem(_("Preferences"), self.show_preferences, "preferences-system-symbolic"),
                  separator(),
                  MenuItem(_("Quit"), self.quit_app, "application-exit-symbolic")]
        self.tray.set_menu(items)

    def _update_animation(self):
        animate = self.prefs.character != "none" and (self.state.working or self._hop_started is not None)
        if animate and not self._anim:
            self._anim = GLib.timeout_add(1000 // TRAY_FPS, self._tick)
        elif not animate and self._anim:
            GLib.source_remove(self._anim)
            self._anim = 0
            self._render_tray()

    def _tick(self):
        loop = 0.8 / min(max(len(self.state.working), 1), 3) ** 0.5
        self._phase = (self._phase + 1 / TRAY_FPS / loop) % 1
        self._render_tray()
        if not (self.state.working or self._hop_started is not None):
            self._anim = 0
            self._render_tray()
            return False
        return True

    # Window ----------------------------------------------------------------

    def show_window(self):
        if self.window is None:
            self.window = UsageWindow(self, self.state)
            self.window.connect("close-request", self._on_close)
        self.window.refresh()
        self.window.present()
        self._hold(False)

    def toggle_window(self):
        if self.window and self.window.get_visible() and self.window.is_active():
            self.window.close()
        else:
            self.show_window()

    def _on_close(self, window):
        if self.prefs.run_in_background and self.tray and self.tray.available:
            window.set_visible(False)
            self._hold(True)
            return True
        return False

    def _hold(self, on: bool):
        """Keep running with no window while the tray icon is there."""
        if on and not self._held:
            self.hold()
        elif not on and self._held:
            Gio.Application.release(self)
        self._held = on

    def quit_app(self):
        self._hold(False)
        if self.window:
            self.window.destroy()
        self.quit()

    def show_preferences(self):
        self.show_window()
        sources = self.state.snapshot.sources if self.state.snapshot else {}
        PreferencesDialog(self.prefs, sources, self._prefs_changed, lambda: self.apply_flags(["--rescan"])).present(self.window)

    def _prefs_changed(self):
        self.apply_flags()
        self._menu_sig = None
        self._render_tray()
        self._update_animation()
        if self.window:
            self.window.refresh()

    def show_about(self):
        self.show_window()
        about = Adw.AboutDialog(application_name="UsageAI Bar", application_icon=APP_ID, version=__version__,
                                developer_name="Kutluhan Gül", license_type=Gtk.License.MIT_X11,
                                website="https://github.com/kutluhangil/UsageAI-Bar",
                                comments=_("Token usage, API-equivalent cost and active time for Claude Code, "
                                           "Codex, Antigravity and Gemini CLI."))
        about.present(self.window)


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv if argv is None else argv
    background = "--background" in argv
    app = UsageApp(background=background)
    return app.run([a for a in argv if a != "--background"])
