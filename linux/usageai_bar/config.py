"""Preferences in $XDG_CONFIG_HOME/usageai-bar/settings.json, the same choices as the macOS app."""

from __future__ import annotations

import json
import os
from dataclasses import asdict, dataclass, field, fields
from pathlib import Path

MENU_TEXTS = ("none", "today_cost", "week_cost", "today_tokens")
CHARACTERS = ("bit", "orbit", "bars", "none")
SOUNDS = ("off", "every_turn", "long_turns")


def config_dir() -> Path:
    return Path(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")) / "usageai-bar"


@dataclass
class Preferences:
    menu_text: str = "today_cost"
    default_period: str = "today"
    character: str = "bit"
    color_by_provider: bool = True
    sound: str = "long_turns"
    disabled: list[str] = field(default_factory=list)
    refresh_prices: bool = True
    subscriptions: dict[str, float] = field(default_factory=dict)
    language: str = "system"
    run_in_background: bool = True

    @classmethod
    def load(cls, path: Path | None = None) -> Preferences:
        path = path or config_dir() / "settings.json"
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            return cls()
        known = {f.name for f in fields(cls)}
        prefs = cls(**{k: v for k, v in data.items() if k in known})
        if prefs.menu_text not in MENU_TEXTS:
            prefs.menu_text = "today_cost"
        if prefs.character not in CHARACTERS:
            prefs.character = "bit"
        if prefs.sound not in SOUNDS:
            prefs.sound = "long_turns"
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
        return flags

    @property
    def monthly_subscription(self) -> float:
        return sum(v for v in self.subscriptions.values() if v > 0)
