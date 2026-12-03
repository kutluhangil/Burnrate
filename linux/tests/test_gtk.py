"""Tests that need PyGObject, cairo and a display; they run in the Ubuntu container."""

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
    def test_sprites_render_every_kind(self):
        from usageai_bar.tray import sprites
        for kind in sprites.KINDS:
            for working in (False, True):
                s = sprites.render(kind, 0.3, 0.5, working, (0.85, 0.47, 0.34), 22)
                data = sprites.argb_bytes(s)
                self.assertEqual(len(data), 22 * 22 * 4)
                self.assertTrue(any(data[i] for i in range(0, len(data), 4)), kind)  # some opaque pixels

    def test_walk_frames_differ(self):
        from usageai_bar.tray import sprites
        a = sprites.argb_bytes(sprites.render("bit", 0.1, 0, True, (1, 0, 0), 22))
        b = sprites.argb_bytes(sprites.render("bit", 0.3, 0, True, (1, 0, 0), 22))
        self.assertNotEqual(a, b)


@unittest.skipUnless(HAVE_GTK, "needs GTK 4 and a display")
class CoreProcessTest(unittest.TestCase):
    def test_reads_events_from_child(self):
        from usageai_bar.core import CoreProcess
        from usageai_bar.model import Snapshot, TurnDone
        snapshot = json.dumps(json.loads(FIXTURE.read_text()))
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / "usageai-core"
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
    def test_window_builds_from_fixture(self):
        from usageai_bar.config import Preferences
        from usageai_bar.model import Snapshot
        from usageai_bar.ui.app import State
        from usageai_bar.ui.window import UsageWindow
        Adw.init()
        state = State(Preferences())
        state.snapshot = Snapshot.from_json(json.loads(FIXTURE.read_text()))
        app = Adw.Application(application_id="io.github.kutluhangil.UsageAIBar.Test")
        app.prefs = state.prefs
        win = UsageWindow(app, state)
        for pid in ("today", "week", "month", "year", "all"):
            win.toggles[pid].set_active(True)
            self.assertTrue(win.cost.get_label().startswith("~$"))
        self.assertTrue(win.body.get_visible())


if __name__ == "__main__":
    os.environ.setdefault("GDK_BACKEND", "x11")
    unittest.main()
