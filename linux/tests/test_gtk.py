"""Tests that need PyGObject, cairo and a display; they run in the Ubuntu container."""

import dataclasses
import json
import os
import stat
import tempfile
import unittest
from pathlib import Path

try:
    import gi

    gi.require_version("Gtk", "4.0")
    gi.require_version("Adw", "1")
    from gi.repository import Adw, GLib, Gtk
    HAVE_GTK = Gtk.init_check() if hasattr(Gtk, "init_check") else True
except (ImportError, ValueError):
    HAVE_GTK = False

FIXTURE = Path(__file__).resolve().parents[2] / "core" / "testdata" / "snapshot-v1.json"


@unittest.skipUnless(HAVE_GTK, "needs GTK 4 and a display")
class TrayTest(unittest.TestCase):
    def test_sprites_render_every_clip(self):
        from burnrate.tray import sprites
        for provider in ("claude", "codex", "antigravity", "gemini"):
            for working in (False, True):
                s = sprites.render("lottie", 0.3, working, 22, provider)
                data = sprites.argb_bytes(s)
                self.assertEqual(len(data), 22 * 22 * 4)
                self.assertTrue(any(data[i] for i in range(0, len(data), 4)), provider)  # some opaque pixels

    def test_walk_frames_differ(self):
        from burnrate.tray import sprites
        a = sprites.argb_bytes(sprites.render("lottie", 0.1, True, 22))
        b = sprites.argb_bytes(sprites.render("lottie", 0.3, True, 22))
        self.assertNotEqual(a, b)


@unittest.skipUnless(HAVE_GTK, "needs GTK 4 and a display")
class CoreProcessTest(unittest.TestCase):
    def test_reads_events_from_child(self):
        from burnrate.core import CoreProcess
        from burnrate.model import Snapshot, TurnDone
        snapshot = json.dumps(json.loads(FIXTURE.read_text()))
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / "burnrate-core"
            fake.write_text("#!/bin/sh\n"
                            f"echo '{snapshot}'\n"
                            "echo '{\"type\":\"done\",\"provider\":\"claude\",\"project\":\"P\",\"duration_s\":5}'\n"
                            "cat > /dev/null\n")
            fake.chmod(fake.stat().st_mode | stat.S_IEXEC)
            events = []
            loop = GLib.MainLoop()
            proc = CoreProcess(str(fake), lambda e: (events.append(e), len(events) == 2 and loop.quit()))
            proc.start(["--offline"])
            GLib.timeout_add_seconds(10, loop.quit)
            loop.run()
            proc.stop()
        self.assertIsInstance(events[0], Snapshot)
        self.assertEqual(events[1], TurnDone("claude", "P", 5))


@unittest.skipUnless(HAVE_GTK, "needs GTK 4 and a display")
class WindowTest(unittest.TestCase):
    def state(self, **prefs):
        from burnrate.config import Preferences
        from burnrate.model import Snapshot
        from burnrate.ui.app import State
        Adw.init()
        state = State(Preferences(**prefs))
        data = json.loads(FIXTURE.read_text())
        data["periods"].setdefault("last30", data["periods"]["month"])  # the core sends it; the fixture predates it
        state.snapshot = Snapshot.from_json(data)
        return state

    def app(self, name, state):
        app = Adw.Application(application_id=f"io.github.kutluhangil.Burnrate.{name}")
        app.prefs = state.prefs
        return app

    def test_window_builds_from_fixture(self):
        from burnrate.ui.window import UsageWindow
        state = self.state()
        win = UsageWindow(self.app("Test", state), state)
        for pid in ("today", "week", "month", "year", "all"):
            win.toggles[pid].set_active(True)
            self.assertTrue(win.cost.text.startswith("~$"), win.cost.text)
        self.assertIn("overview", win.tabs)
        tools = [t for t in win.tabs if t != "overview"]
        self.assertTrue(tools)
        win.open_tab(tools[0])
        self.assertEqual(win.tab, tools[0])
        self.assertIsNone(win.cost)  # a tool page has no cost tile
        self.assertGreater(len(list(_children(win.body))), 3)

    def test_tab_shortcuts(self):
        from burnrate.ui.window import UsageWindow
        state = self.state()
        win = UsageWindow(self.app("Keys", state), state)
        tools = [t for t in win.tabs if t != "overview"]
        win.open_nth_tab(2)
        self.assertEqual(win.tab, tools[0])
        win.open_nth_tab(1)
        self.assertEqual(win.tab, "overview")
        win.open_nth_tab(len(tools) + 2)  # no such tab: nothing changes
        self.assertEqual(win.tab, "overview")

    def test_cost_tile_shows_the_first_scan(self):
        from burnrate.ui.window import UsageWindow
        state = self.state()
        ready = state.snapshot
        state.snapshot = dataclasses.replace(ready, scan_state="scanning", scan_progress=0.42)
        win = UsageWindow(self.app("Scan", state), state)
        self.assertIn("Scanning 42%", _labels(win.body))
        state.snapshot = ready
        win.refresh()
        self.assertFalse([t for t in _labels(win.body) if t.startswith("Scanning")])

    def test_overview_shows_the_burst(self):
        from burnrate.ui.window import UsageWindow
        state = self.state()
        self.assertIsNotNone(state.snapshot.burst)  # the fixture has a Claude burst
        win = UsageWindow(self.app("Burst", state), state)
        texts = _labels(win.body)
        self.assertIn("Sub-agents", texts)
        self.assertIn("Claude", texts)
        state.snapshot = dataclasses.replace(state.snapshot, burst=None)
        win.refresh()
        self.assertNotIn("Sub-agents", _labels(win.body))

    def test_idle_animation_setting(self):
        from burnrate.config import Preferences
        from burnrate.ui.app import sprite_animates
        on, off = Preferences(), Preferences(idle_animation=False)
        self.assertTrue(on.idle_animation)  # the default keeps the sleeping character moving
        self.assertTrue(sprite_animates(on, False, True, False))
        self.assertFalse(sprite_animates(off, False, True, False))  # idle: no timer
        self.assertTrue(sprite_animates(off, True, True, False))    # a tool works: it moves
        self.assertFalse(sprite_animates(on, True, False, False))   # no tray
        self.assertFalse(sprite_animates(on, True, True, True))     # Reduce Motion

    def test_every_tile_currency_and_settings(self):
        from burnrate.model import parse_event
        from burnrate.ui.preferences import PreferencesDialog
        from burnrate.ui.window import UsageWindow
        state = self.state(currency="TRY", show_last30=True, show_quotas=True, daily_budget=50, hidden_tiles=[])
        state.quota = parse_event('{"type":"quota","fetched_at":"2026-12-03T15:00:00Z","providers":[{"id":"claude",'
                                  '"state":"ok","plan":"pro","windows":[{"id":"weekly","label":"Week",'
                                  '"used_percent":91,"resets_at":"2026-12-08T09:00:00Z"}]}]}')
        state.docker = json.loads((FIXTURE.parent / "docker-v1.json").read_text())
        win = UsageWindow(self.app("Test2", state), state)
        self.assertIn("last30", win.toggles)
        self.assertTrue(win.cost.text.startswith("~₺"), win.cost.text)
        win.toggles["last30"].set_active(True)
        self.assertEqual(win.period, "last30")
        dialog = PreferencesDialog(state, lambda: None, lambda: None)
        self.assertEqual(list(dialog.pages), ["general", "panel", "layout", "limits", "money", "tools", "tray"])
        dialog.rebuild("layout")
        self.assertEqual(dialog.get_visible_page_name(), "layout")

    def test_welcome_window(self):
        from burnrate.config import Preferences
        from burnrate.ui.welcome import WelcomeWindow
        Adw.init()
        with tempfile.TemporaryDirectory() as tmp:
            os.environ["XDG_CONFIG_HOME"] = tmp
            prefs = Preferences()
            done = []
            app = Adw.Application(application_id="io.github.kutluhangil.Burnrate.TestWelcome")
            win = WelcomeWindow(app, prefs, tray_available=True, on_done=lambda: done.append(True))
            self.assertIsNotNone(win.autostart_row)
            self.assertIsNotNone(win.tray_row)
            for _step in range(3):
                win.start_button.emit("clicked")
            self.assertEqual(win.step, 3)
            win.refresh_limits()
            win.start_button.emit("clicked")
            self.assertEqual(done, [True])
            self.assertTrue(prefs.onboarding_done)


def _children(box):
    child = box.get_first_child()
    while child is not None:
        yield child
        child = child.get_next_sibling()


if __name__ == "__main__":
    os.environ.setdefault("GDK_BACKEND", "x11")
    unittest.main()


def _labels(widget):
    """Every label text under a widget."""
    texts = [widget.get_label()] if isinstance(widget, Gtk.Label) else []
    for child in _children(widget):
        texts += _labels(child)
    return texts
