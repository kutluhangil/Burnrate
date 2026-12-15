"""Adw.Application: the core process, the tray character and the window."""

from __future__ import annotations

import json
import locale
import shutil
import sys
import time
from datetime import datetime

from gi.repository import Adw, Gdk, Gio, GLib, Gtk

from .. import APP_ID, __version__, board, fmt, legacy, popup
from ..budget import BudgetWatcher
from ..config import Preferences
from ..core import CoreProcess, find_core
from ..export import daily_csv
from ..i18n import _, decimal, language, set_language
from ..model import LiveSession, Problem, QuotaReport, Snapshot, TurnDone
from ..tray import sprites
from ..tray.sni import MenuItem, TrayIcon, separator
from . import theme
from .preferences import PreferencesDialog
from .welcome import WelcomeWindow
from .window import UsageWindow

TRAY_FPS = 12
DOCKER_EVERY_S = 15


def tray_stride(working: bool, smooth: bool) -> int:
    """Sprite frames held per drawn frame: the tray icon is redrawn only every `stride` frames."""
    return {(True, True): 1, (False, True): 3, (True, False): 2, (False, False): 6}[(working, smooth)]


def sprite_animates(prefs: Preferences, working: bool, tray_ok: bool, reduce_motion: bool) -> bool:
    """Whether the tray character needs a timer: never without a tray, under Reduce Motion or with no
    character, and while idle only when the sleep animation is on."""
    return (tray_ok and not reduce_motion and prefs.character != "none"
            and (working or prefs.idle_animation))


class State:
    def __init__(self, prefs: Preferences):
        self.prefs = prefs
        self.snapshot: Snapshot | None = None
        self.sessions: list[LiveSession] = []
        self.problems: dict[str, str] = {}
        self.quota: QuotaReport | None = None
        self.statusline: dict | None = None  # burnrate-core statusline status
        self.docker: dict | None = None      # burnrate-core docker, while the Docker tile is shown
        self.last_update: datetime | None = None

    @property
    def working(self) -> list[LiveSession]:
        return [s for s in self.sessions if s.working]


class UsageApp(Adw.Application):
    def __init__(self, background: bool = False, show_welcome: bool = False):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.prefs = Preferences.load()
        set_language(self.prefs.language)
        self.state = State(self.prefs)
        self.start_hidden = background
        self._force_welcome = show_welcome
        self.window: UsageWindow | None = None
        self.welcome_window: WelcomeWindow | None = None
        self.prefs_dialog: PreferencesDialog | None = None
        self.tray: TrayIcon | None = None
        self.core: CoreProcess | None = None
        self.core_binary: str | None = None
        self.budget = BudgetWatcher()
        self._flags: list[str] | None = None
        self._phase = 0.0
        self._anim = 0
        self._anim_ms = 0
        self._lead = "claude"
        self._held = False
        self._tray_ready = False
        self._bg_wait_id = 0
        self._window_dirty = False
        self.popup = False        # the panel is a tray drop-down (layer shell), not a normal window
        self._popup_click: tuple[int, int] | None = None
        self._menu_sig = None
        self._icon_sig = None
        self._told_limits: set[str] = set()
        self._docker_timer = 0
        self._docker_busy = False

    # Start-up --------------------------------------------------------------

    def do_startup(self):
        Adw.Application.do_startup(self)
        theme.install(Gdk.Display.get_default())
        self.popup = popup.supported()
        for name, handler, accels in (
            ("preferences", lambda *_a: self.show_preferences(), ["<Control>comma"]),
            ("refresh", lambda *_a: self.refresh(), ["<Control>r"]),
            ("export-csv", lambda *_a: self.export("csv"), []),
            ("export-json", lambda *_a: self.export("json"), []),
            ("welcome", lambda *_a: self.show_welcome(open_main=False), []),
            ("about", lambda *_a: self.show_about(), []),
            ("show", lambda *_a: self.show_window(), []),
            ("quit", lambda *_a: self.quit_app(), ["<Control>q"]),
        ):
            action = Gio.SimpleAction.new(name, None)
            action.connect("activate", handler)
            self.add_action(action)
            if accels:
                self.set_accels_for_action("app." + name, accels)

        self.tray = TrayIcon("Burnrate", self.toggle_window)
        self.tray.on_available = self._on_tray_available
        self.tray.on_ready = self._on_tray_ready
        self.tray.start()
        binary = self.core_binary = find_core()
        if binary is None:
            self.state.problems["core"] = _("burnrate-core was not found.")
        else:
            self.core = CoreProcess(binary, self.on_event)
            self.apply_flags()
            self.statusline("status")
        self._render_tray()

    def do_activate(self):
        if self._force_welcome:
            self._force_welcome = False
            self.start_hidden = False
            self.show_welcome(open_main=True)
            return
        if self.start_hidden:
            if not self._tray_ready:
                self._hold(True)
                if not self._bg_wait_id:
                    self._bg_wait_id = GLib.timeout_add(1500, self._finish_bg_startup)
                return
            if self.tray and self.tray.available:
                self.start_hidden = False
                self._hold(True)
                return
        self.start_hidden = False
        if not self.prefs.onboarding_done:
            self.show_welcome(open_main=True)
            return
        self.show_window()

    def _on_tray_available(self, ok: bool) -> None:
        if self.welcome_window is not None:
            self.welcome_window.set_tray_available(ok)
        self._render_tray()
        self._update_animation()

    def _on_tray_ready(self, _ok: bool) -> None:
        self._tray_ready = True
        if self.start_hidden:
            self._finish_bg_startup()

    def _finish_bg_startup(self) -> bool:
        if self._bg_wait_id:
            GLib.source_remove(self._bg_wait_id)
            self._bg_wait_id = 0
        if not self.start_hidden:
            return False
        self.start_hidden = False
        if self.tray and self.tray.available:
            self._hold(True)
            return False
        if not self.prefs.onboarding_done:
            self.show_welcome(open_main=True)
        else:
            self.show_window()
        return False

    def do_shutdown(self):
        if self._bg_wait_id:
            GLib.source_remove(self._bg_wait_id)
            self._bg_wait_id = 0
        self._stop_docker()
        if self.core:
            self.core.stop(wait=True)
        if self.tray:
            self.tray.stop()
        Adw.Application.do_shutdown(self)

    def apply_flags(self, extra: list[str] | None = None):
        flags = self.prefs.core_flags()
        if self.core and (extra or flags != self._flags):
            self._flags = flags
            self.core.start(flags, one_shot=extra or ())

    # Events ----------------------------------------------------------------

    def on_event(self, event):
        if isinstance(event, Snapshot):
            self.state.snapshot = event
            self.state.last_update = datetime.now()
            if event.scan_state == "ready":
                self.state.problems.pop("core", None)
                self._check_budget(event)
                self._check_limits(event)
            if self.welcome_window is not None:
                self.welcome_window.refresh_data()
        elif isinstance(event, list):
            self.state.sessions = event
            if self.state.working:
                self._lead = max(self.state.working, key=lambda s: s.last_event_at).provider
        elif isinstance(event, TurnDone):
            self._turn_finished(event)
        elif isinstance(event, Problem):
            self.state.problems[event.source] = event.message
        elif isinstance(event, QuotaReport):
            self.state.quota = event
        if self.window:
            if self.window.get_visible():
                self.window.refresh()
            else:
                self._window_dirty = True
        self._render_tray()
        self._update_animation()

    def _turn_finished(self, done: TurnDone):
        play = self.prefs.sound == "every_turn" or (self.prefs.sound == "long_turns" and done.duration_s >= 120)
        if play and shutil.which("canberra-gtk-play"):
            Gio.Subprocess.new(["canberra-gtk-play", "--id=complete"], Gio.SubprocessFlags.STDERR_SILENCE)

    def _check_budget(self, s: Snapshot):
        for pid, level, used, limit in self.budget.check(s, self.prefs.daily_budget, self.prefs.monthly_budget):
            money = fmt.money(used, decimal(), self.prefs.display(s.fx))
            cap = fmt.money(limit, decimal(), self.prefs.display(s.fx))
            if level >= 100:
                title = _("Today's budget reached") if pid == "today" else _("This month's budget reached")
            else:
                title = _("Close to today's budget") if pid == "today" else _("Close to this month's budget")
            note = Gio.Notification.new(title)
            note.set_body(_("{used} of {limit}, API equivalent").format(used=money, limit=cap))
            self.send_notification(f"budget-{pid}", note)

    def _check_limits(self, s: Snapshot):
        if not self.prefs.limit_alerts:
            return
        for pid, wid, level in board.limit_alerts(s, self._told_limits):
            title = _("Limit reached") if level >= 100 else _("Limit almost used")
            card = board.Card(wid, wid, 0, None, "measured")
            note = Gio.Notification.new(title)
            note.set_body(f"{fmt.provider_name(pid)} · {board.window_title(card)}")
            self.send_notification(f"limit-{pid}-{wid}-{level}", note)

    # One-shot core commands: the status line and Docker -------------------------------------

    def core_once(self, args: list[str], done) -> None:
        """Runs burnrate-core once without blocking and calls done(json or None, problem or None)."""
        if not self.core_binary:
            done(None, _("burnrate-core was not found."))
            return
        proc = Gio.Subprocess.new([self.core_binary, *args],
                                  Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE)

        def finished(p, result):
            try:
                _ok, out, err = p.communicate_utf8_finish(result)
            except GLib.Error as e:
                done(None, e.message)
                return
            if not p.get_successful():
                done(None, (err or "").strip() or _("burnrate-core {cmd} failed").format(cmd=args[0]))
                return
            try:
                done(json.loads(out), None)
            except ValueError:
                done(None, _("burnrate-core {cmd} failed").format(cmd=args[0]))
        proc.communicate_utf8_async(None, None, finished)

    def statusline(self, arg: str) -> None:
        """status, install or uninstall; install and uninstall run only from a click in Settings."""
        def done(data, problem):
            if problem:
                self.state.problems["statusline"] = problem
            else:
                self.state.problems.pop("statusline", None)
                self.state.statusline = data
            if self.prefs_dialog is not None:
                self.prefs_dialog.rebuild("limits")
            if self.welcome_window is not None:
                self.welcome_window.refresh_limits()
            if self.window and self.window.get_visible():
                self.window.refresh()
        self.core_once(["statusline", arg], done)

    def _docker_wanted(self) -> bool:
        return bool(self.window and self.window.get_mapped()) and "docker" in self.prefs.shown_tiles

    def _sync_docker(self) -> None:
        if self._docker_wanted() and not self._docker_timer:
            self._docker_timer = GLib.timeout_add_seconds(DOCKER_EVERY_S, self._read_docker)
            self._read_docker()
        elif not self._docker_wanted():
            self._stop_docker()

    def _stop_docker(self) -> None:
        if self._docker_timer:
            GLib.source_remove(self._docker_timer)
            self._docker_timer = 0

    def _read_docker(self) -> bool:
        if not self._docker_wanted():
            self._docker_timer = 0
            return False
        if not self._docker_busy:
            self._docker_busy = True

            def done(data, _problem):
                self._docker_busy = False
                if data is not None and data != self.state.docker:
                    self.state.docker = data
                    if self.window and self.window.get_visible():
                        self.window.refresh()
            self.core_once(["docker"], done)
        return True

    def refresh(self):
        """Rereads the logs and refreshes prices now."""
        if self.core:
            self._flags = None
            self.apply_flags()

    def export(self, kind: str):
        s = self.state.snapshot
        if s is None:
            return
        dialog = Gtk.FileDialog(title=_("Export usage"), initial_name=f"burnrate-{datetime.now():%Y-%m-%d}.{kind}")
        dialog.save(self.window, None, self._export_to, kind)

    def _export_to(self, dialog, result, kind):
        try:
            target = dialog.save_finish(result)
        except GLib.Error:
            return  # cancelled
        if kind == "csv":
            data = daily_csv(self.state.snapshot).encode()
        elif self.core_binary:
            proc = Gio.Subprocess.new([self.core_binary, "json", "--offline"],
                                      Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE)
            _ok, out, _err = proc.communicate(None, None)
            data = out.get_data() if out else b""
        else:
            return
        target.replace_contents(data, None, False, Gio.FileCreateFlags.REPLACE_DESTINATION, None)

    # Tray ------------------------------------------------------------------

    def _menu_text(self) -> str:
        s = self.state.snapshot
        base = ""
        if s:
            today, week = s.periods.get("today"), s.periods.get("week")
            cur = self.prefs.display(s.fx)
            base = {
                "today_cost": today and fmt.money(today.cost, decimal(), cur),
                "week_cost": week and fmt.money(week.cost, decimal(), cur),
                "today_tokens": today and fmt.tokens(today.tokens.total, decimal()),
            }.get(self.prefs.menu_text) or ""
        if not self.state.working:
            return base
        active = max(self.state.working, key=lambda x: x.last_event_at)
        now_ts = datetime.now(active.started_at.tzinfo).timestamp()
        return fmt.working_menu_label(
            base,
            self.prefs.show_working_text,
            self.prefs.show_working_timer,
            active.started_at.timestamp(),
            now_ts,
            language(),
        )

    def _render_tray(self):
        if not self.tray:
            return
        working = bool(self.state.working)
        kind = self.prefs.character if self.prefs.character != "none" else "claude"
        clip = sprites.clip_info(working, self._lead)
        idx = sprites.frame_index(self._phase, working, self._lead)
        sig = (kind, clip.id, idx)
        if sig != self._icon_sig:
            self._icon_sig = sig
            pixmaps = []
            for size in (22, 44):
                surface = sprites.render(kind, self._phase, working, size, provider=self._lead)
                pixmaps.append((size, size, sprites.argb_bytes(surface)))
            self.tray.set_icon(pixmaps)
        self.tray.set_label(self._menu_text())
        s = self.state.snapshot
        today = s.periods.get("today") if s else None
        cur = self.prefs.display(s.fx) if s else fmt.USD
        body = _("Today ~{cost}").format(cost=fmt.money(today.cost, decimal(), cur)) if today else ""
        if self.state.working:
            w = self.state.working[0]
            body += f"\n{fmt.provider_name(w.provider)} · {w.project}"
        self.tray.set_tooltip("Burnrate", body)
        self._update_menu(body)

    def _update_menu(self, status: str):
        sig = (status, self.window is not None and self.window.get_visible())
        if sig == self._menu_sig:
            return
        self._menu_sig = sig
        items = []
        if status:
            items += [MenuItem(status.split("\n")[0], enabled=False), separator()]
        items += [MenuItem(_("Open Burnrate"), self.show_window, "view-grid-symbolic"),
                  MenuItem(_("Preferences"), self.show_preferences, "preferences-system-symbolic"),
                  separator(),
                  MenuItem(_("Quit"), self.quit_app, "application-exit-symbolic")]
        self.tray.set_menu(items)

    def _update_animation(self):
        tray_ok = bool(self.tray and self.tray.available)
        sprite_anim = sprite_animates(self.prefs, bool(self.state.working), tray_ok, theme.reduce_motion())
        text_anim = tray_ok and bool(self.state.working) and (self.prefs.show_working_text or self.prefs.show_working_timer)
        if sprite_anim:
            working = bool(self.state.working)
            clip = sprites.clip_info(working, self._lead)
            ms = max(40, round(1000 / clip.fps)) * tray_stride(working, self.prefs.smooth_character)
        else:
            ms = 1000 if text_anim else 0
        if ms and ms != self._anim_ms:
            if self._anim:
                GLib.source_remove(self._anim)
            self._anim_ms = ms
            self._anim = GLib.timeout_add(ms, self._tick)
        elif not ms and self._anim:
            GLib.source_remove(self._anim)
            self._anim = 0
            self._anim_ms = 0
            self._render_tray()

    def _tick(self):
        tray_ok = bool(self.tray and self.tray.available)
        sprite_anim = sprite_animates(self.prefs, bool(self.state.working), tray_ok, theme.reduce_motion())
        text_anim = tray_ok and bool(self.state.working) and (self.prefs.show_working_text or self.prefs.show_working_timer)
        if sprite_anim:
            clip = sprites.clip_info(bool(self.state.working), self._lead)
            duration = max(clip.frames / clip.fps, 0.2)
            step_s = (self._anim_ms / 1000.0) if self._anim_ms else (1 / TRAY_FPS)
            self._phase = (self._phase + step_s / duration) % 1
        self._render_tray()
        if not (sprite_anim or text_anim):
            self._anim = 0
            self._anim_ms = 0
            self._render_tray()
            return False
        return True

    # Window ----------------------------------------------------------------

    def show_window(self, click: tuple[int, int] | None = None):
        if self.window is None:
            self.window = UsageWindow(self, self.state, popup=self.popup)
            self.window.connect("close-request", self._on_close)
            self.window.connect("map", lambda *_a: self._sync_docker())
            self.window.connect("unmap", lambda *_a: self._stop_docker())
            self._window_dirty = False
        elif self._window_dirty:
            self._window_dirty = False
            self.window.refresh()
        opening = not self.window.get_visible()
        if self.popup and opening:
            if click is not None:
                self._popup_click = click
            popup.place(self.window, self._popup_click, self.window.SIZE)
        self.window.present()
        if opening:
            self.window.opened()  # after present: animations on an unmapped widget skip to the end
        self._hold(False)

    def toggle_window(self, x: int = 0, y: int = 0):
        if self.popup and self.window and time.monotonic() - self.window.hidden_at < 0.4:
            return  # the click on the icon took the focus and closed the drop-down: it stays closed
        if self.window and self.window.get_visible() and self.window.is_active():
            self.window.close()
        else:
            self.show_window((x, y) if (x, y) != (0, 0) else None)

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

    def show_preferences(self, page: str | None = None):
        self.show_window()
        if self.prefs_dialog is None:
            self.prefs_dialog = PreferencesDialog(self.state, self.prefs_changed,
                                                  lambda: self.apply_flags(["--rescan"]), self.statusline)
            self.prefs_dialog.connect("closed", lambda *_a: setattr(self, "prefs_dialog", None))
            self.prefs_dialog.present(self.window)
            self.statusline("status")
        if page:
            self.prefs_dialog.set_visible_page_name(page)

    def prefs_changed(self):
        set_language(self.prefs.language)
        self.apply_flags()
        self._menu_sig = None
        self._render_tray()
        self._update_animation()
        self._sync_docker()
        if self.window:
            self.window.refresh()

    def show_welcome(self, open_main: bool = True):
        if self.welcome_window is not None:
            self.welcome_window.present()
            return
        tray_ok = bool(self.tray and self.tray.available)
        win = WelcomeWindow(self, self.prefs, tray_ok, lambda: self.show_window() if open_main else None,
                            state=self.state, on_statusline=self.statusline)
        win.connect("close-request", self._on_welcome_close)
        self.welcome_window = win
        win.present()

    def _on_welcome_close(self, _window):
        self.welcome_window = None
        return False

    def show_about(self):
        self.show_window()
        about = Adw.AboutDialog(application_name="Burnrate", application_icon=APP_ID, version=__version__,
                                developer_name="Kutluhan Gül", license_type=Gtk.License.MIT_X11,
                                website="https://github.com/kutluhangil/Burnrate",
                                comments=_("Token usage, API-equivalent cost and active time for Claude Code, "
                                           "Codex, Antigravity and Gemini CLI."))
        about.present(self.window)


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv if argv is None else argv
    popup.forget_preload()
    try:
        locale.setlocale(locale.LC_ALL, "")  # day and month names in the desktop's language
    except locale.Error:
        pass
    legacy.migrate()
    background = "--background" in argv
    show_welcome = "--welcome" in argv
    app = UsageApp(background=background, show_welcome=show_welcome)
    return app.run([a for a in argv if a not in ("--background", "--welcome")])
