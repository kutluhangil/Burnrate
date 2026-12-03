import json
import re
import tempfile
import unittest
from datetime import date
from pathlib import Path

from usageai_bar import fmt
from usageai_bar.config import Preferences
from usageai_bar.model import Day, DayEntry

PKG = Path(__file__).resolve().parents[1] / "usageai_bar"


def day(d: str, cost: float) -> Day:
    return Day(d, {"claude": DayEntry(cost, 10, 60)})


class FormatTest(unittest.TestCase):
    def test_numbers(self):
        self.assertEqual(fmt.money(1523.04), "$1,523")
        self.assertEqual(fmt.money(12.4), "$12.40")
        self.assertEqual(fmt.money(1523.04, ","), "$1.523")
        self.assertEqual(fmt.money(12.4, ","), "$12,40")
        self.assertEqual(fmt.tokens(3_900_000_000), "3.9B")
        self.assertEqual(fmt.tokens(245_000_000), "245M")
        self.assertEqual(fmt.tokens(12_000), "12K")
        self.assertEqual(fmt.tokens(1_250_000, ","), "1,2M")
        self.assertEqual(fmt.tokens(950), "950")
        self.assertEqual(fmt.duration(220_800), "61h 20m")
        self.assertEqual(fmt.duration(720, "sa", "dk"), "12dk")


class ChartTest(unittest.TestCase):
    today = date(2026, 12, 3)  # a Thursday

    def test_week_starts_monday_and_fills_gaps(self):
        bars = fmt.bars("week", [day("2026-12-01", 5)], self.today)
        self.assertEqual([b.key for b in bars], ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03"])
        self.assertEqual((bars[0].cost, bars[1].cost), (0, 5))

    def test_today_and_month(self):
        self.assertEqual(len(fmt.bars("today", [], self.today)), 14)
        self.assertEqual(len(fmt.bars("month", [], self.today)), 3)

    def test_year_and_all_are_monthly(self):
        daily = [day("2025-11-20", 1), day("2026-02-02", 2), day("2026-02-10", 3)]
        year = fmt.bars("year", daily, self.today)
        self.assertEqual(len(year), 12)
        self.assertEqual(year[1].cost, 5)
        all_ = fmt.bars("all", daily, self.today)
        self.assertEqual((all_[0].key, len(all_)), ("2025-11", 14))

    def test_subscription_prorated(self):
        self.assertAlmostEqual(fmt.subscription_fee(30.44, "2026-12-01", self.today), 3)
        self.assertEqual(fmt.subscription_fee(0, "2026-12-01", self.today), 0)


class PreferencesTest(unittest.TestCase):
    def test_defaults_flags_and_persistence(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            p = Preferences.load(path)
            self.assertEqual((p.character, p.menu_text, p.core_flags()), ("bit", "today_cost", []))
            p.refresh_prices = False
            p.disabled = ["gemini", "codex"]
            p.subscriptions = {"claude": 200, "codex": 20}
            p.save(path)
            q = Preferences.load(path)
            self.assertEqual(q.core_flags(), ["--offline", "--disable", "codex,gemini"])
            self.assertEqual(q.monthly_subscription, 220)

    def test_bad_file_and_values(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text("{oops")
            self.assertEqual(Preferences.load(path).character, "bit")
            path.write_text(json.dumps({"character": "crab", "unknown": 1, "sound": "loud"}))
            p = Preferences.load(path)
            self.assertEqual((p.character, p.sound), ("bit", "long_turns"))


class TranslationTest(unittest.TestCase):
    def test_every_string_is_translated(self):
        tr = json.loads((PKG / "tr.json").read_text(encoding="utf-8"))
        keys = set()
        for f in PKG.rglob("*.py"):
            text = f.read_text(encoding="utf-8")
            for m in re.finditer(r'_\(\s*((?:"[^"]*"\s*)+)\)', text):
                keys.add("".join(re.findall(r'"([^"]*)"', m.group(1))))
            keys.update(re.findall(r"_\('([^']*)'\)", text))
        keys.update(["Today", "Week", "Month", "Year", "All"])
        self.assertEqual(sorted(keys - set(tr)), [])
        self.assertEqual(sorted(set(tr) - keys), [])
        for k, v in tr.items():
            self.assertEqual(re.findall(r"\{\w+\}", k), re.findall(r"\{\w+\}", v), k)
