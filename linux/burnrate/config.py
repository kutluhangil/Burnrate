"""Preferences in $XDG_CONFIG_HOME/burnrate/settings.json, the same choices as the macOS app."""

from __future__ import annotations

import json
import os
from dataclasses import asdict, dataclass, field, fields
from pathlib import Path

from . import fmt
from .model import LAST30, PERIOD_IDS, Rates

MENU_TEXTS = ("none", "today_cost", "week_cost", "today_tokens")
CHARACTERS = ("claude", "none")
SOUNDS = ("off", "every_turn", "long_turns")
CURRENCIES = ("USD", "EUR", "TRY")
# Overview's boxes in their default order, and the ones hidden until the user adds them.
TILES = ("cost", "limits", "tokens", "active", "spend", "tools", "projects", "sessions", "docker", "coverage")
HIDDEN_TILES = ("projects", "docker", "coverage")
PLAN_CHOICES = {"claude": ("pro", "max-5x", "max-20x"), "copilot": ("pro", "pro-plus", "max", "business", "enterprise")}


def config_dir() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")) / "burnrate"


@dataclass
class Preferences:
    menu_text: str = "today_cost"
    default_period: str = "today"
    character: str = "claude"
    show_working_text: bool = True
    show_working_timer: bool = False
    sound: str = "long_turns"
    disabled: list[str] = field(default_factory=list)
    refresh_prices: bool = True
    subscriptions: dict[str, float] = field(default_factory=dict)
    language: str = "system"
    run_in_background: bool = True
    # Money: costs are worked out in USD and shown in `currency`.
    currency: str = "USD"
    fetch_rates: bool = True
    manual_rates: dict[str, float] = field(default_factory=dict)
    daily_budget: float = 0.0    # USD, 0 = none
    monthly_budget: float = 0.0
    show_last30: bool = False
    show_quotas: bool = False    # live quota over the network
    panel_order: list[str] = field(default_factory=lambda: list(TILES))
    hidden_tiles: list[str] = field(default_factory=lambda: list(HIDDEN_TILES))
    open_on_tool: bool = True    # the window opens on the tab of the tool that is working
    limit_alerts: bool = True
    plans: dict[str, str] = field(default_factory=dict)
    smooth_character: bool = False  # every tray frame; by default every second or sixth is held
    idle_animation: bool = True  # the sleeping character moves while no tool works; off: no idle timer
    onboarding_done: bool = False

    @classmethod
    def load(cls, path: Path | None = None) -> Preferences:
        path = path or config_dir() / "settings.json"
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return cls()
        if not isinstance(data, dict):
            return cls()
        known = {f.name for f in fields(cls)}
        prefs = cls(**{k: v for k, v in data.items() if k in known})
        if "hidden_tiles" not in data:  # 0.5 kept the extra boxes behind switches
            prefs.hidden_tiles = [t for t in HIDDEN_TILES if not data.get(f"show_{t}")]
        # Existing installs upgrading from earlier versions skip the first-run welcome.
        if "onboarding_done" not in data:
            prefs.onboarding_done = True
        if prefs.menu_text not in MENU_TEXTS:
            prefs.menu_text = "today_cost"
        if prefs.character not in CHARACTERS:
            prefs.character = "claude"
        if prefs.sound not in SOUNDS:
            prefs.sound = "long_turns"
        if prefs.currency not in CURRENCIES:
            prefs.currency = "USD"
        prefs.panel_order = tile_order(prefs.panel_order)
        prefs.hidden_tiles = [t for t in dict.fromkeys(prefs.hidden_tiles or ()) if t in TILES]
        prefs.plans = {k: v for k, v in (prefs.plans or {}).items() if v in PLAN_CHOICES.get(k, ())}
        return prefs

    @property
    def shown_tiles(self) -> list[str]:
        return [t for t in self.panel_order if t not in self.hidden_tiles]

    def save(self, path: Path | None = None) -> None:
        path = path or config_dir() / "settings.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".tmp")
        tmp.write_text(json.dumps(asdict(self), indent=2, sort_keys=True), encoding="utf-8")
        tmp.replace(path)

    def core_flags(self) -> list[str]:
        flags = [] if self.refresh_prices else ["--offline"]
        if self.disabled:
            flags += ["--disable", ",".join(sorted(self.disabled))]
        if self.currency == "USD" or not self.fetch_rates:
            flags.append("--no-fx")
        if self.show_quotas:
            flags.append("--quotas")
        plans = [f"{k}={self.plans[k]}" for k in PLAN_CHOICES if self.plans.get(k)]
        if plans:
            flags += ["--plan", ",".join(plans)]
        return flags

    @property
    def periods(self) -> list[str]:
        ids = list(PERIOD_IDS)
        if self.show_last30:
            ids.insert(3, LAST30)
        return ids

    def display(self, fx: Rates | None) -> fmt.Currency:
        """The chosen currency with its rate: typed in by hand, else downloaded, else USD."""
        if self.currency == "USD":
            return fmt.USD
        rate = self.manual_rates.get(self.currency) or (fx.rates.get(self.currency) if fx else None)
        return fmt.Currency(self.currency, rate) if rate and rate > 0 else fmt.USD

    @property
    def monthly_subscription(self) -> float:
        return sum(v for v in self.subscriptions.values() if v > 0)


def tile_order(stored) -> list[str]:
    """A stored order read back: unknown names dropped, boxes added since put after their neighbour."""
    order = [t for t in dict.fromkeys(stored or ()) if t in TILES]
    for i, t in enumerate(TILES):
        if t in order:
            continue
        at = next((order.index(TILES[j]) + 1 for j in range(i - 1, -1, -1) if TILES[j] in order), 0)
        order.insert(at, t)
    return order
