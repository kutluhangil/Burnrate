"""Usage history to a file: CSV from the daily totals, JSON from the core's own snapshot."""

from __future__ import annotations

import csv
import io

from .model import Snapshot


def daily_csv(s: Snapshot) -> str:
    out = io.StringIO()
    w = csv.writer(out, lineterminator="\n")
    w.writerow(["date", "tool", "cost_usd", "tokens", "active_minutes"])
    for day in s.daily:
        for pid, e in sorted(day.providers.items()):
            w.writerow([day.date, pid, f"{e.cost:.4f}", e.tokens, round(e.active_s / 60)])
    return out.getvalue()
