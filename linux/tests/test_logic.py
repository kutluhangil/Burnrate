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
        self.assertEqual(len(fmt.bars("last30", [], self.today)), 30)

    def test_year_and_all_are_monthly(self):
        daily = [day("2025-11-20", 1), day("2026-02-02", 2), day("2026-02-10", 3)]
        year = fmt.bars("year", daily, self.today)
        self.assertEqual(len(year), 12)
        self.assertEqual(year[1].cost, 5)
        all_ = fmt.bars("all", daily, self.today)
        self.assertEqual((all_[0].key, len(all_)), ("2025-11", 14))

    def test_subscription_prorated(self):
        self.assertAlmostEqual(fmt.subscription_fee(30.44, "2026-12-01", self.today), 3)
        self.assertAlmostEqual(fmt.subscription_fee(30.44, None, self.today, "2026-11-01"), 33)
        self.assertEqual(fmt.subscription_fee(0, "2026-12-01", self.today), 0)

    def test_working_status_and_sprite_resolution(self):
        from usageai_bar.config import resolve_kind
        self.assertEqual(len(fmt.EN_VERBS), 40)
        self.assertEqual(len(fmt.TR_VERBS), 40)
        self.assertEqual(fmt.elapsed_clock(42), "0:42")
        self.assertEqual(fmt.elapsed_clock(3725), "1:02:05")
        self.assertEqual(fmt.elapsed_clock(-5), "0:00")
        v1 = fmt.working_verb(100, 101, "tr")
        v2 = fmt.working_verb(100, 105, "tr")
        self.assertNotEqual(v1, v2)
        self.assertEqual(
            fmt.working_menu_label("$10,60", True, True, 100, 142, "tr"),
            f"$10,60 · {fmt.working_verb(100, 142, 'tr')} 0:42",
        )
        self.assertEqual(
            fmt.working_menu_label("", True, False, 100, 142, "en"),
            fmt.working_verb(100, 142, "en"),
        )
        self.assertEqual(resolve_kind("auto", "claude"), "unicode")
        self.assertEqual(resolve_kind("auto", "codex"), "helix")
        self.assertEqual(resolve_kind("auto", "antigravity"), "levitate")
        self.assertEqual(resolve_kind("auto", "gemini"), "spark")
        self.assertEqual(resolve_kind("orbit", "claude"), "orbit")


class PreferencesTest(unittest.TestCase):
    def test_defaults_flags_and_persistence(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            p = Preferences.load(path)
            self.assertEqual((p.character, p.menu_text, p.core_flags()), ("bit", "today_cost", ["--no-fx"]))
            p.refresh_prices = False
            p.character = "auto"
            p.show_working_text = False
            p.show_working_timer = True
            p.disabled = ["gemini", "codex"]
            p.subscriptions = {"claude": 200, "codex": 20}
            p.save(path)
            q = Preferences.load(path)
            self.assertEqual((q.character, q.show_working_text, q.show_working_timer), ("auto", False, True))
            self.assertEqual(q.core_flags(), ["--offline", "--disable", "codex,gemini", "--no-fx"])
            self.assertEqual(q.monthly_subscription, 220)
            q.currency, q.show_quotas, q.show_last30 = "TRY", True, True
            self.assertEqual(q.core_flags()[-1:], ["--quotas"])
            self.assertNotIn("--no-fx", q.core_flags())
            self.assertEqual(q.periods, ["today", "week", "month", "last30", "year", "all"])

    def test_currency(self):
        from usageai_bar.model import Rates
        p = Preferences(currency="TRY")
        fx = Rates("2026-12-03", {"EUR": 0.92, "TRY": 50.0})
        self.assertEqual(p.display(None), fmt.USD)  # no rate yet: stays in dollars
        self.assertEqual(fmt.money(12.4, ",", p.display(fx)), "₺620,00")
        p.manual_rates = {"TRY": 40.0}
        self.assertEqual(fmt.money(100, ".", p.display(fx)), "₺4,000")
        p.currency = "EUR"
        self.assertEqual(fmt.money(10, ".", p.display(fx)), "€9.20")

    def test_budget_alerts_once_per_level(self):
        from usageai_bar.budget import BudgetWatcher
        from usageai_bar.model import Snapshot
        snap = json.loads((PKG.parents[1] / "core" / "testdata" / "snapshot-v1.json").read_text())
        s = Snapshot.from_json(snap)
        with tempfile.TemporaryDirectory() as tmp:
            w = BudgetWatcher(Path(tmp) / "b.json")
            today = s.periods["today"].cost
            self.assertEqual([x[1] for x in w.check(s, today / 0.9, 0)], [80])
            self.assertEqual(w.check(s, today / 0.9, 0), [])
            self.assertEqual([x[1] for x in w.check(s, today, 0)], [100])
            self.assertEqual(BudgetWatcher(Path(tmp) / "b.json").check(s, today, 0), [])
        self.assertEqual((fmt.budget_level(5, 0), fmt.budget_level(7, 10), fmt.budget_level(10, 10)), (0, 0, 100))

    def test_export_csv(self):
        from usageai_bar.export import daily_csv
        from usageai_bar.model import Snapshot
        s = Snapshot.from_json(json.loads((PKG.parents[1] / "core" / "testdata" / "snapshot-v1.json").read_text()))
        lines = daily_csv(s).splitlines()
        self.assertEqual(lines[0], "date,tool,cost_usd,tokens,active_minutes")
        self.assertTrue(lines[1].startswith(s.daily[0].date))

    def test_bad_file_and_values(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text("{oops")
            self.assertEqual(Preferences.load(path).character, "bit")
            path.write_text(json.dumps({"character": "crab", "unknown": 1, "sound": "loud"}))
            p = Preferences.load(path)
            self.assertEqual((p.character, p.sound), ("bit", "long_turns"))


class UpdateCheckTest(unittest.TestCase):
    def test_parse_compare_and_download(self):
        from usageai_bar import update_check
        raw = json.dumps({
            "tag_name": "v0.3.0",
            "html_url": "https://github.com/kutluhangil/UsageAI-Bar/releases/tag/v0.3.0",
            "assets": [
                {"name": "usageai-bar_0.3.0_amd64.deb",
                 "browser_download_url": "https://github.com/kutluhangil/UsageAI-Bar/releases/download/v0.3.0/usageai-bar_0.3.0_amd64.deb"},
                {"name": "usageai-bar_0.3.0_arm64.deb",
                 "browser_download_url": "https://github.com/kutluhangil/UsageAI-Bar/releases/download/v0.3.0/usageai-bar_0.3.0_arm64.deb"},
                {"name": "PKGBUILD",
                 "browser_download_url": "https://github.com/kutluhangil/UsageAI-Bar/releases/download/v0.3.0/PKGBUILD"},
            ],
        })
        rel = update_check.parse(raw)
        self.assertIsNotNone(rel)
        self.assertEqual(rel.version, "0.3.0")
        self.assertTrue(update_check.is_newer("v0.3.0", "0.2.0"))
        self.assertTrue(update_check.is_newer("0.10.0", "0.9.9"))
        self.assertFalse(update_check.is_newer("0.2.0", "0.2.0"))
        self.assertTrue(update_check.download_url(rel, update_check.suffixes_for("aarch64", False)).endswith("_arm64.deb"))
        self.assertTrue(update_check.download_url(rel, update_check.suffixes_for("x86_64", False)).endswith("_amd64.deb"))
        self.assertTrue(update_check.download_url(rel, update_check.suffixes_for("x86_64", True)).endswith("PKGBUILD"))
        self.assertEqual(update_check.download_url(rel, [".dmg"]), rel.page)
        self.assertIsNone(update_check.parse("oops"))
        self.assertIsNone(update_check.parse(json.dumps({"tag_name": "v1.0", "html_url": "http://insecure"})))
        self.assertIsNone(update_check.parse(json.dumps({"tag_name": "v1.0", "html_url": "https://evil.example/rel"})))
        evil_asset = update_check.parse(json.dumps({
            "tag_name": "v1.0",
            "html_url": "https://github.com/kutluhangil/UsageAI-Bar/releases/tag/v1.0",
            "assets": [{"name": "a.deb", "browser_download_url": "https://evil.example/a.deb"}],
        }))
        self.assertIsNotNone(evil_asset)
        self.assertEqual(evil_asset.assets, ())


class TranslationTest(unittest.TestCase):
    def test_every_string_is_translated(self):
        tr = json.loads((PKG / "tr.json").read_text(encoding="utf-8"))
        keys = set()
        for f in PKG.rglob("*.py"):
            text = f.read_text(encoding="utf-8")
            for m in re.finditer(r'_\(\s*((?:"[^"]*"\s*)+)\)', text):
                keys.add("".join(re.findall(r'"([^"]*)"', m.group(1))))
            keys.update(re.findall(r"_\('([^']*)'\)", text))
        # Names looked up from these tables at run time.
        for table in ("PERIOD_NAMES", "WINDOW_NAMES"):
            for f in PKG.rglob("*.py"):
                m = re.search(table + r" = \{(.*?)\}", f.read_text(encoding="utf-8"), re.S)
                if m:
                    keys.update(re.findall(r':\s*"([^"]*)"', m.group(1)))
        self.assertEqual(sorted(keys - set(tr)), [])
        self.assertEqual(sorted(set(tr) - keys), [])
        for k, v in tr.items():
            self.assertEqual(re.findall(r"\{\w+\}", k), re.findall(r"\{\w+\}", v), k)
