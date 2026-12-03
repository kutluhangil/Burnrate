"""Budget alerts: a notification at 80 % and at 100 % of the daily or monthly limit, once each per
day or month. What was already sent is kept in $XDG_STATE_HOME/usageai-bar/budget.json."""

from __future__ import annotations

import json
import os
from pathlib import Path

from . import fmt
from .model import Snapshot


def state_file() -> Path:
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return Path(base) / "usageai-bar" / "budget.json"


class BudgetWatcher:
    def __init__(self, path: Path | None = None):
        self.path = path or state_file()
        try:
            self.sent: dict[str, str] = json.loads(self.path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            self.sent = {}

    def check(self, s: Snapshot, daily: float, monthly: float) -> list[tuple[str, int, float, float]]:
        """Alerts due now as (period, level, used, limit); each is returned once."""
        due = []
        for pid, limit in (("today", daily), ("month", monthly)):
            period = s.periods.get(pid)
            if period is None or period.start is None:
                continue
            level = fmt.budget_level(period.cost, limit)
            # Zero-padded so "100" sorts after "080".
            stamp = f"{period.start}#{level:03d}"
            if level and self.sent.get(pid, "") < stamp:
                self.sent[pid] = stamp
                due.append((pid, level, period.cost, limit))
        if due:
            self._save()
        return due

    def _save(self) -> None:
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            self.path.write_text(json.dumps(self.sent), encoding="utf-8")
        except OSError:
            pass
