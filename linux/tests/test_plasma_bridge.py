"""Unit tests for the KDE Plasma bridge view-state builder, preferences, and AF_UNIX IPC."""

from __future__ import annotations

import json
import os
import stat
import tempfile
import threading
import time
import unittest
from datetime import datetime, timezone
from pathlib import Path
from unittest import mock

from usageai_bar import plasma_bridge
from usageai_bar.config import Preferences
from usageai_bar.i18n import set_language
from usageai_bar.model import LiveSession, Snapshot

FIXTURE = Path(__file__).resolve().parents[2] / "core" / "testdata" / "snapshot-v1.json"


class ViewStateTest(unittest.TestCase):
    def tearDown(self):
        set_language("en")

    def test_builds_english_and_turkish_view_state(self):
        snap = Snapshot.from_json(json.loads(FIXTURE.read_text(encoding="utf-8")))
        now = datetime(2026, 12, 3, 10, 15, 30, tzinfo=timezone.utc)
        sessions = [
            LiveSession("claude", "UsageAI-Bar", "working", datetime(2026, 12, 3, 10, 10, 0, tzinfo=timezone.utc), now),
        ]
        prefs = Preferences(language="en", subscriptions={"claude": 200.0})
        set_language("en")
        en = plasma_bridge.build_view_state(prefs, snap, sessions, {}, now, seq=4, hop_seq=1, now=now)
        self.assertTrue(en["ready"])
        self.assertEqual(en["seq"], 4)
        self.assertEqual(en["hop_seq"], 1)
        self.assertTrue(en["tray"]["working"])
        self.assertEqual(en["tray"]["lead"], "claude")
        self.assertEqual(en["tray"]["accent_hex"], "#D97757")
        self.assertTrue(en["periods"]["today"]["cost_text"].startswith("~$"))
        self.assertEqual(len(en["live"]), 1)
        self.assertEqual(en["live"][0]["project"], "UsageAI-Bar")
        self.assertIn("Today", en["strings"])

        prefs_tr = Preferences(language="tr")
        set_language("tr")
        tr = plasma_bridge.build_view_state(prefs_tr, snap, [], {}, now, seq=5, hop_seq=1, now=now)
        self.assertEqual(tr["lang"], "tr")
        self.assertEqual(tr["decimal"], ",")
        self.assertFalse(tr["tray"]["working"])
        self.assertEqual(tr["strings"]["Today"], "Bugün")

    def test_apply_pref_update_persists_and_flags_core_changes(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            with mock.patch("usageai_bar.config.config_dir", return_value=Path(tmp)):
                prefs = Preferences()
                self.assertFalse(plasma_bridge.apply_pref_update(prefs, "character", "orbit"))
                self.assertEqual(prefs.character, "orbit")
                self.assertFalse(plasma_bridge.apply_pref_update(prefs, "character", "invalid"))
                self.assertEqual(prefs.character, "orbit")
                self.assertTrue(plasma_bridge.apply_pref_update(prefs, "disabled", ["gemini", "invalid"]))
                self.assertEqual(prefs.disabled, ["gemini"])
                self.assertTrue(plasma_bridge.apply_pref_update(prefs, "refresh_prices", False))
                loaded = Preferences.load(path)
                self.assertEqual((loaded.character, loaded.disabled, loaded.refresh_prices), ("orbit", ["gemini"], False))


class BridgeSocketTest(unittest.TestCase):
    def test_unix_socket_wait_and_set(self):
        snapshot = json.dumps(json.loads(FIXTURE.read_text(encoding="utf-8")))
        with tempfile.TemporaryDirectory() as tmp:
            fake = Path(tmp) / "usageai-core"
            fake.write_text(
                "#!/bin/sh\n"
                f"echo '{snapshot}'\n"
                "echo '{\"type\":\"done\",\"provider\":\"claude\",\"project\":\"P\",\"duration_s\":5}'\n"
                "cat > /dev/null\n",
                encoding="utf-8",
            )
            fake.chmod(fake.stat().st_mode | stat.S_IEXEC)
            with mock.patch.dict(os.environ, {"XDG_RUNTIME_DIR": tmp, "XDG_CONFIG_HOME": tmp, "USAGEAI_CORE": str(fake)}):
                srv = plasma_bridge.BridgeServer()
                t = threading.Thread(target=srv.serve, daemon=True)
                t.start()
                deadline = time.monotonic() + 5.0
                while not plasma_bridge.socket_path().exists() and time.monotonic() < deadline:
                    time.sleep(0.02)
                try:
                    ping = json.loads(plasma_bridge._request({"cmd": "ping"}))
                    self.assertTrue(ping["ok"])
                    state = json.loads(plasma_bridge._request({"cmd": "wait", "since": 0, "timeout": 3.0}))
                    # Wait briefly if snapshot arrived just after initial seq=1
                    if not state["ready"]:
                        state = json.loads(plasma_bridge._request({"cmd": "wait", "since": state["seq"], "timeout": 3.0}))
                    self.assertTrue(state["ready"])
                    updated = json.loads(plasma_bridge._request({"cmd": "set", "key": "character", "value": "bars"}))
                    self.assertEqual(updated["prefs"]["character"], "bars")
                finally:
                    srv._stop_event.set()
                    with srv._cond:
                        srv._cond.notify_all()
                    t.join(timeout=3.0)
