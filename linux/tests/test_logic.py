import json
import re
import tempfile
import unittest
from datetime import date
from pathlib import Path

from burnrate import fmt
from burnrate.config import Preferences
from burnrate.model import Day, DayEntry

PKG = Path(__file__).resolve().parents[1] / "burnrate"
FIXTURE = Path(__file__).resolve().parents[2] / "core" / "testdata" / "snapshot-v1.json"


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

    def test_working_status(self):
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


class PreferencesTest(unittest.TestCase):
    def test_idle_animation_survives_old_files_and_saves(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text('{"character": "claude"}', encoding="utf-8")  # written before the setting existed
            p = Preferences.load(path)
            self.assertTrue(p.idle_animation)
            p.idle_animation = False
            p.save(path)
            self.assertFalse(Preferences.load(path).idle_animation)

    def test_defaults_flags_and_persistence(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            p = Preferences.load(path)
            self.assertEqual((p.character, p.menu_text, p.core_flags()), ("claude", "today_cost", ["--no-fx"]))
            p.refresh_prices = False
            p.character = "none"
            p.show_working_text = False
            p.show_working_timer = True
            p.disabled = ["gemini", "codex"]
            p.subscriptions = {"claude": 200, "codex": 20}
            p.save(path)
            q = Preferences.load(path)
            self.assertEqual((q.character, q.show_working_text, q.show_working_timer), ("none", False, True))
            self.assertEqual(q.core_flags(), ["--offline", "--disable", "codex,gemini", "--no-fx"])
            self.assertEqual(q.monthly_subscription, 220)
            q.currency, q.show_quotas, q.show_last30 = "TRY", True, True
            self.assertEqual(q.core_flags()[-1:], ["--quotas"])
            self.assertNotIn("--no-fx", q.core_flags())
            self.assertEqual(q.periods, ["today", "week", "month", "last30", "year", "all"])

    def test_currency(self):
        from burnrate.model import Rates
        p = Preferences(currency="TRY")
        fx = Rates("2026-12-03", {"EUR": 0.92, "TRY": 50.0})
        self.assertEqual(p.display(None), fmt.USD)  # no rate yet: stays in dollars
        self.assertEqual(fmt.money(12.4, ",", p.display(fx)), "₺620,00")
        p.manual_rates = {"TRY": 40.0}
        self.assertEqual(fmt.money(100, ".", p.display(fx)), "₺4,000")
        p.currency = "EUR"
        self.assertEqual(fmt.money(10, ".", p.display(fx)), "€9.20")

    def test_budget_alerts_once_per_level(self):
        from burnrate.budget import BudgetWatcher
        from burnrate.model import Snapshot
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
        from burnrate.export import daily_csv
        from burnrate.model import Snapshot
        s = Snapshot.from_json(json.loads((PKG.parents[1] / "core" / "testdata" / "snapshot-v1.json").read_text()))
        lines = daily_csv(s).splitlines()
        self.assertEqual(lines[0], "date,tool,cost_usd,tokens,active_minutes")
        self.assertTrue(lines[1].startswith(s.daily[0].date))

    def test_bad_file_and_values(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            path.write_text("{oops")
            self.assertEqual(Preferences.load(path).character, "claude")
            path.write_text(json.dumps({"character": "crab", "unknown": 1, "sound": "loud"}))
            p = Preferences.load(path)
            self.assertEqual((p.character, p.sound), ("claude", "long_turns"))


    def test_panel_layout_plans_and_upgrade(self):
        from burnrate.config import HIDDEN_TILES, TILES, tile_order
        p = Preferences()
        self.assertEqual(p.shown_tiles, [t for t in TILES if t not in HIDDEN_TILES])
        self.assertTrue(p.open_on_tool and p.limit_alerts and not p.smooth_character)
        p.plans = {"copilot": "pro", "claude": "max-5x"}
        self.assertEqual(p.core_flags()[-2:], ["--plan", "claude=max-5x,copilot=pro"])
        order = tile_order(["spend", "nope", "cost", "spend"])
        self.assertEqual((order[0], len(order)), ("spend", len(TILES)))
        self.assertEqual(order.index("limits"), order.index("cost") + 1)  # added after its neighbour
        self.assertEqual(sorted(tile_order([])), sorted(TILES))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "settings.json"
            # 0.5 kept the extra boxes behind switches; an upgrade keeps what was turned on.
            path.write_text(json.dumps({"show_projects": True, "show_coverage": False, "plans": {"claude": "ultra"},
                                        "panel_order": ["tools", "cost"], "hidden_tiles_typo": 1}))
            q = Preferences.load(path)
            self.assertEqual(q.hidden_tiles, ["docker", "coverage"])
            self.assertEqual(q.plans, {})
            self.assertLess(q.panel_order.index("tools"), q.panel_order.index("cost"))
            self.assertEqual(len(q.panel_order), len(TILES))
            q.hidden_tiles = ["spend"]
            q.save(path)
            self.assertEqual(Preferences.load(path).hidden_tiles, ["spend"])


class BoardTest(unittest.TestCase):
    def setUp(self):
        from burnrate.i18n import set_language
        from burnrate.model import Snapshot
        set_language("en")
        self.snapshot = Snapshot.from_json(json.loads(FIXTURE.read_text()))

    def test_limit_board_ranks_readings(self):
        from burnrate import board
        from burnrate.model import parse_event
        quota = parse_event('{"type":"quota","fetched_at":"2026-12-03T15:00:00Z","providers":[{"id":"claude",'
                            '"state":"ok","windows":[{"id":"weekly","label":"Week","used_percent":12,'
                            '"resets_at":"2026-12-08T09:00:00Z"},{"id":"extra","label":"Extra","used_percent":5}]}]}')
        prefs = Preferences()
        plain = board.limit_board(self.snapshot, quota, prefs)
        self.assertEqual([b.id for b in plain], [i for i in board.ORDER if i in {b.id for b in plain}])
        self.assertNotIn("extra", [c.id for b in plain for c in b.windows])  # live quota is off
        prefs.show_quotas = True
        claude = next(b for b in board.limit_board(self.snapshot, quota, prefs) if b.id == "claude")
        kinds = {c.id: c.kind for c in claude.windows}
        self.assertEqual(kinds["extra"], "live")
        self.assertNotEqual(kinds["weekly"], "live")  # a reading measured here wins
        self.assertEqual(claude.windows[0].id, "session")

    def test_sentence_tempo_and_alerts(self):
        from datetime import datetime, timedelta, timezone
        from burnrate import board
        at = datetime(2026, 12, 3, 12, 0, tzinfo=timezone.utc)
        full = board.Card("session", "5h", 100, at + timedelta(hours=2), "measured")
        self.assertEqual(board.tool_sentence([full], at)[1], "over")
        roomy = board.Card("weekly", "Week", 30, None, "measured")
        self.assertEqual(board.tool_sentence([roomy], at), ("70% left · plenty of room", ""))
        self.assertEqual(board.tool_sentence([board.Card("weekly", "Week", 30, None, "derived")], at)[0], "Estimates only")
        self.assertEqual(board.tool_sentence([], at)[0], "No limit reading yet")
        half = board.Card("session", "5h", 80, at + timedelta(minutes=150), "measured", minutes=300)
        self.assertEqual(board.tempo(half, at), 30)
        self.assertEqual(board.reset_text(at + timedelta(hours=3), at), "resets in 3h 0m")
        told: set[str] = set()
        first = board.limit_alerts(self.snapshot, told)
        self.assertTrue(all(level in (80, 100) for _p, _w, level in first))
        self.assertEqual(board.limit_alerts(self.snapshot, told), [])  # once per window and level
        for pid, _w, _l in first:
            self.assertNotEqual(next(lim for lim in self.snapshot.limits if lim.id == pid).source, "plan")

    def test_tool_tabs(self):
        from burnrate import board
        prefs = Preferences(disabled=["codex"])
        tabs = board.tool_tabs(self.snapshot, prefs)
        self.assertNotIn("codex", tabs)
        self.assertTrue(set(tabs) <= set(board.TOOL_TABS))
        self.assertEqual(board.tool_tabs(None, prefs), [])


class UpdateCheckTest(unittest.TestCase):
    def test_parse_compare_and_download(self):
        from burnrate import update_check
        raw = json.dumps({
            "tag_name": "v0.3.0",
            "html_url": "https://github.com/kutluhangil/Burnrate/releases/tag/v0.3.0",
            "assets": [
                {"name": "burnrate_0.3.0_amd64.deb",
                 "browser_download_url": "https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0/burnrate_0.3.0_amd64.deb"},
                {"name": "burnrate_0.3.0_arm64.deb",
                 "browser_download_url": "https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0/burnrate_0.3.0_arm64.deb"},
                {"name": "PKGBUILD",
                 "browser_download_url": "https://github.com/kutluhangil/Burnrate/releases/download/v0.3.0/PKGBUILD"},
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
            "html_url": "https://github.com/kutluhangil/Burnrate/releases/tag/v1.0",
            "assets": [{"name": "a.deb", "browser_download_url": "https://evil.example/a.deb"}],
        }))
        self.assertIsNotNone(evil_asset)
        self.assertEqual(evil_asset.assets, ())


class PopupTest(unittest.TestCase):
    def test_placement_follows_the_tray(self):
        from burnrate.popup import GAP, placement
        wide = (1920, 0, 2560, 1080)  # a second screen right of the first, its panel on top
        # under an icon near the top right corner: kept inside the screen
        self.assertEqual(placement(wide, (4400, 20), (400, 780)), (True, 2560 - 400 - GAP, 780))
        # under an icon in the middle of the top panel: centred on it
        self.assertEqual(placement(wide, (3200, 15), (400, 780)), (True, 1280 - 200, 780))
        # a bottom panel on the first screen, icon at the far left: above it, kept inside
        self.assertEqual(placement((0, 0, 1920, 1080), (10, 1060), (400, 780)), (False, GAP, 780))
        # a short screen: the panel shrinks to fit beside a system panel
        top, _left, height = placement((0, 0, 1280, 720), (1200, 700), (400, 780))
        self.assertFalse(top)
        self.assertEqual(height, 720 - 2 * GAP - 90)
        # no click: top right corner
        self.assertEqual(placement(wide, None, (400, 780)), (True, 2560 - 400 - GAP, 780))

    def test_preload_is_given_back(self):
        import os
        from burnrate import popup
        saved = dict(os.environ)
        try:
            os.environ["BURNRATE_LAYER_SHELL"] = "libother.so"
            os.environ["LD_PRELOAD"] = "libgtk4-layer-shell.so.0 libother.so"
            popup.forget_preload()
            self.assertEqual(os.environ.get("LD_PRELOAD"), "libother.so")
            self.assertNotIn("BURNRATE_LAYER_SHELL", os.environ)
            os.environ["BURNRATE_LAYER_SHELL"] = ""
            os.environ["LD_PRELOAD"] = "libgtk4-layer-shell.so.0"
            popup.forget_preload()
            self.assertNotIn("LD_PRELOAD", os.environ)
        finally:
            os.environ.clear()
            os.environ.update(saved)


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
        for table in ("PERIOD_NAMES", "WINDOW_NAMES", "SHORT_WINDOWS", "TILE_NAMES", "KIND_BADGE"):
            for f in PKG.rglob("*.py"):
                m = re.search(table + r" = \{(.*?)\}", f.read_text(encoding="utf-8"), re.S)
                if m:
                    keys.update(re.findall(r':\s*"([^"]*)"', m.group(1)))
        self.assertEqual(sorted(keys - set(tr)), [])
        self.assertEqual(sorted(set(tr) - keys), [])
        for k, v in tr.items():
            self.assertEqual(re.findall(r"\{\w+\}", k), re.findall(r"\{\w+\}", v), k)
