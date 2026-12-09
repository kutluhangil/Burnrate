import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "linux"))

from burnrate.model import PERIOD_IDS, Snapshot  # noqa: E402

FIXTURE = ROOT / "core" / "testdata" / "snapshot-v1.json"


class SnapshotTest(unittest.TestCase):
    def test_decodes_shared_fixture(self):
        s = Snapshot.from_json(json.loads(FIXTURE.read_text()))
        self.assertEqual(set(s.periods), set(PERIOD_IDS))
        today = s.periods["today"]
        t = today.tokens
        self.assertEqual(t.total, t.input + t.output + t.cache_read + t.cache_write)
        self.assertEqual(today.by_provider[0].top_model, "claude-opus-5-5")
        self.assertIsNone(s.periods["all"].start)
        self.assertEqual(s.daily[0].providers["claude"].cost, 107.98)
        self.assertEqual(s.sources["gemini"], "missing")
        self.assertEqual(today.projects[0].providers, ("claude", "codex"))
        self.assertEqual((s.periods["month"].forecast, today.forecast), (2450.67, None))
        self.assertEqual((s.files["claude"], s.skipped["antigravity"]), (120, 2))
        self.assertEqual(s.fx.rates["TRY"], 50.883)
        self.assertEqual([x.id for x in s.limits], ["claude", "codex", "antigravity", "copilot", "copilot"])
        self.assertEqual(s.limits[0].windows[1].pace.risk, "over")
        self.assertEqual([x.cost for x in s.limits[0].windows[1].spend], [182.57, 298.94, 273.56])
        self.assertEqual(s.quota_spend["claude"]["weekly_opus"][0].tokens, 260000000)
        self.assertIsNone(s.limits[0].windows[0].pace.exhausts_at)
        self.assertEqual((s.limits[4].source, s.limits[4].windows[0].confidence), ("plan", "derived"))
        self.assertEqual(s.burst.factor, 6.5)
        self.assertEqual([r.provider for r in s.recent], ["claude", "codex"])
        self.assertIsNone(s.recent[1].model)
        self.assertEqual(s.limits[0].source, "statusline")
        self.assertEqual(s.limits[1].plan, "plus")
        self.assertIsNone(s.limits[2].windows[0].minutes)
        self.assertTrue(s.limits[3].windows[0].stale)

    def test_rejects_unknown_version(self):
        data = json.loads(FIXTURE.read_text())
        data["v"] = 99
        with self.assertRaises(ValueError):
            Snapshot.from_json(data)


if __name__ == "__main__":
    unittest.main()


class EventTest(unittest.TestCase):
    def test_every_event_type(self):
        from burnrate.model import LiveSession, Problem, TurnDone, parse_event
        s = parse_event(json.dumps(json.loads(FIXTURE.read_text())))
        self.assertIsInstance(s, Snapshot)
        sessions = parse_event('{"type":"activity","sessions":[{"provider":"claude","project":"Demo","state":"working",'
                               '"started_at":"2026-12-03T10:04:12.123456789+03:00","last_event_at":"2026-12-03T10:15:02+03:00"}]}')
        self.assertIsInstance(sessions[0], LiveSession)
        self.assertTrue(sessions[0].working)
        self.assertIsNone(sessions[0].branch)
        meta = parse_event('{"type":"activity","sessions":[{"provider":"claude","project":"Demo","state":"idle",'
                           '"started_at":"2026-12-03T10:04:12+03:00","last_event_at":"2026-12-03T10:15:02+03:00",'
                           '"branch":"main","client":"claude-vscode"}]}')
        self.assertEqual((meta[0].branch, meta[0].client), ("main", "claude-vscode"))
        self.assertEqual(parse_event('{"type":"done","provider":"codex","project":"X","duration_s":690}'),
                         TurnDone("codex", "X", 690))
        self.assertEqual(parse_event('{"type":"error","source":"antigravity","message":"boom"}'),
                         Problem("antigravity", "boom"))
        self.assertEqual(parse_event('{"type":"activity","sessions":[]}'), [])
        q = parse_event('{"type":"quota","fetched_at":"2026-12-03T15:00:00.123456789Z","providers":['
                        '{"id":"claude","state":"ok","plan":"pro","windows":[{"id":"session","label":"5-hour session",'
                        '"used_percent":12.5,"resets_at":"2026-12-03T21:10:00.104853Z"},{"id":"3p-5h","label":"x",'
                        '"used_percent":0,"resets_at":null}]},{"id":"codex","state":"missing","windows":[]}]}')
        self.assertEqual(q.providers[0].windows[0].used_percent, 12.5)
        self.assertEqual(len(q.providers[0].shown), 1)
        self.assertEqual(q.providers[1].state, "missing")
        self.assertIsNone(parse_event('{"type":"future"}'))
        self.assertIsNone(parse_event("not json"))
        self.assertIsNone(parse_event('{"type":"done"}'))

    def test_parses_z_and_nanoseconds_for_python_310(self):
        from datetime import timezone
        from burnrate.model import _parse_ts
        dt = _parse_ts("2026-12-03T15:00:00.123456789Z")
        self.assertEqual((dt.year, dt.month, dt.day, dt.hour, dt.microsecond, dt.tzinfo),
                         (2026, 12, 3, 15, 123456, timezone.utc))
