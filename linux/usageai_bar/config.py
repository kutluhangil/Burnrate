"""Preferences in $XDG_CONFIG_HOME/usageai-bar/settings.json, the same choices as the macOS app."""

from __future__ import annotations

import json
import os
from dataclasses import asdict, dataclass, field, fields
from pathlib import Path

from . import fmt
from .model import LAST30, PERIOD_IDS, Rates

MENU_TEXTS = ("none", "today_cost", "week_cost", "today_tokens")
CHARACTERS = ("auto", "bit", "unicode", "helix", "levitate", "spark", "orbit", "bars", "none")
PROVIDER_KINDS = {
    "claude": "unicode",
    "codex": "helix",
    "antigravity": "levitate",
    "gemini": "spark",
}
SOUNDS = ("off", "every_turn", "long_turns")
CURRENCIES = ("USD", "EUR", "TRY")


def resolve_kind(kind: str, provider: str = "claude") -> str:
    if kind == "auto":
        return PROVIDER_KINDS.get(provider, "unicode")
    return kind


def config_dir() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")) / "usageai-bar"


@dataclass
class Preferences:
    menu_text: str = "today_cost"
    default_period: str = "today"
    character: str = "bit"
    color_by_provider: bool = True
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
    # Extra sections, all off by default: the window stays simple unless asked.
    show_provider_details: bool = False
    show_projects: bool = False
    show_last30: bool = False
    show_coverage: bool = False
    show_quotas: bool = False
    onboarding_done: bool = False

    @classmethod
    def load(cls, path: Path | None = None) -> Preferences:
        path = path or config_dir() / "settings.json"
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return cls()
        known = {f.name for f in fields(cls)}
        prefs = cls(**{k: v for k, v in data.items() if k in known})
        # Existing installs upgrading from earlier versions skip the first-run welcome.
        if "onboarding_done" not in data:
            prefs.onboarding_done = True
        if prefs.menu_text not in MENU_TEXTS:
            prefs.menu_text = "today_cost"
        if prefs.character not in CHARACTERS:
            prefs.character = "bit"
        if prefs.sound not in SOUNDS:
            prefs.sound = "long_turns"
        if prefs.currency not in CURRENCIES:
            prefs.currency = "USD"
        return prefs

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
