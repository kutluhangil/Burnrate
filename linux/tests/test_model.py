import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "linux"))

from usageai_bar.model import PERIOD_IDS, Snapshot  # noqa: E402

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

    def test_rejects_unknown_version(self):
        data = json.loads(FIXTURE.read_text())
        data["v"] = 99
        with self.assertRaises(ValueError):
            Snapshot.from_json(data)


if __name__ == "__main__":
    unittest.main()


class EventTest(unittest.TestCase):
    def test_every_event_type(self):
        from usageai_bar.model import LiveSession, Problem, TurnDone, parse_event
        s = parse_event(json.dumps(json.loads(FIXTURE.read_text())))
        self.assertIsInstance(s, Snapshot)
        sessions = parse_event('{"type":"activity","sessions":[{"provider":"claude","project":"Demo","state":"working",'
                               '"started_at":"2026-12-03T10:04:12.123456789+03:00","last_event_at":"2026-12-03T10:15:02+03:00"}]}')
        self.assertIsInstance(sessions[0], LiveSession)
        self.assertTrue(sessions[0].working)
        self.assertEqual(parse_event('{"type":"done","provider":"codex","project":"X","duration_s":690}'),
                         TurnDone("codex", "X", 690))
        self.assertEqual(parse_event('{"type":"error","source":"antigravity","message":"boom"}'),
                         Problem("antigravity", "boom"))
        self.assertEqual(parse_event('{"type":"activity","sessions":[]}'), [])
        self.assertIsNone(parse_event('{"type":"future"}'))
        self.assertIsNone(parse_event("not json"))
        self.assertIsNone(parse_event('{"type":"done"}'))
