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
