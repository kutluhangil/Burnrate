"""What the panel says, without GTK: limit cards per tool, the tool page's sentence, window names
and the times around them. The same rules as windows/frontend/app.js and the macOS app."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone

from .config import Preferences
from .i18n import _, language
from .model import LiveSession, Pace, QuotaReport, Snapshot, WindowSpend

ORDER = ("claude", "codex", "antigravity", "copilot", "gemini")
TOOL_TABS = ("claude", "codex", "antigravity")
PERIOD_NAMES = {"today": "Today", "week": "Week", "month": "Month", "last30": "30d", "year": "Year", "all": "All"}
WINDOW_NAMES = {
    "session": "5-hour window", "weekly": "Week", "weekly_opus": "Week, Opus", "weekly_sonnet": "Week, Sonnet",
    "monthly": "Month", "gemini-5h": "Gemini, 5 hours", "gemini-weekly": "Gemini, week",
    "3p-5h": "Claude and GPT, 5 hours", "3p-weekly": "Claude and GPT, week",
}
SHORT_WINDOWS = {
    "session": "5 h", "gemini-5h": "5 h", "3p-5h": "5 h", "weekly": "7 d", "gemini-weekly": "7 d",
    "3p-weekly": "7 d", "weekly_opus": "Opus 7 d", "weekly_sonnet": "Sonnet 7 d", "monthly": "Month",
}
TILE_NAMES = {
    "cost": "Cost", "limits": "Limits", "tokens": "Tokens", "active": "Active time", "spend": "Spend",
    "tools": "Tools", "projects": "Projects", "sessions": "Sessions", "docker": "Docker", "coverage": "Log coverage",
}
KIND_BADGE = {"live": "live", "derived": "estimate", "stale": "old"}
# A reading measured here beats the live quota, which beats a plan estimate; a stale reading
# shows only when nothing newer exists.
RANK = {"measured": 4, "live": 3, "derived": 2, "stale": 1}


@dataclass(frozen=True)
class Card:
    """One limit window as the panel shows it."""
    id: str
    label: str
    used: float
    resets: datetime | None
    kind: str  # measured, live, derived or stale
    minutes: int | None = None
    pace: Pace | None = None
    spend: tuple[WindowSpend, ...] = ()

    @property
    def real(self) -> bool:
        return self.kind in ("measured", "live")


@dataclass
class Board:
    id: str
    plan: str | None
    windows: list[Card]


def now() -> datetime:
    return datetime.now(timezone.utc).astimezone()


def _window_rank(wid: str) -> int:
    if wid == "session" or wid.endswith("-5h"):
        return 0
    if wid == "weekly" or wid.endswith("-weekly"):
        return 1
    if wid.startswith("weekly_"):
        return 2
    return 3 if wid == "monthly" else 4


def limit_board(snapshot: Snapshot | None, quota: QuotaReport | None, prefs: Preferences) -> list[Board]:
    by: dict[str, Board] = {}

    def put(pid: str, card: Card) -> None:
        board = by.setdefault(pid, Board(pid, None, []))
        for i, cur in enumerate(board.windows):
            if cur.id == card.id:
                if RANK[card.kind] > RANK[cur.kind]:
                    board.windows[i] = card
                return
        board.windows.append(card)

    for limit in snapshot.limits if snapshot else ():
        for w in limit.windows:
            kind = "derived" if limit.source == "plan" else "stale" if w.stale else "measured"
            put(limit.id, Card(w.id, w.label, w.used_percent, w.resets_at, kind, w.minutes, w.pace, w.spend))
        if limit.plan and limit.id in by:
            by[limit.id].plan = by[limit.id].plan or limit.plan
    if prefs.show_quotas and quota:
        spends = snapshot.quota_spend if snapshot else {}
        for p in quota.providers:
            for w in p.shown:
                put(p.id, Card(w.id, w.label, w.used_percent, w.resets_at, "live",
                               spend=spends.get(p.id, {}).get(w.id, ())))
            if p.plan and p.id in by:
                by[p.id].plan = by[p.id].plan or p.plan
    out = []
    for pid in ORDER:
        if pid in by:
            by[pid].windows.sort(key=lambda c: (_window_rank(c.id), c.id))
            out.append(by[pid])
    return out


def tool_tabs(snapshot: Snapshot | None, prefs: Preferences) -> list[str]:
    """The tools with a tab: used here, measured here or with logs, and not turned off."""
    if snapshot is None:
        return []
    seen = {x.id for x in snapshot.periods["all"].by_provider} if "all" in snapshot.periods else set()
    seen |= {lim.id for lim in snapshot.limits}
    seen |= {pid for pid, state in snapshot.sources.items() if state in ("ok", "partial")}
    return [pid for pid in TOOL_TABS if pid in seen and pid not in prefs.disabled]


def working_session(sessions: list[LiveSession]) -> LiveSession | None:
    working = [s for s in sessions if s.working]
    return max(working, key=lambda s: s.last_event_at) if working else None


def percent(x: float) -> str:
    return f"%{round(x)}" if language() == "tr" else f"{round(x)}%"


def window_short(c: Card) -> str:
    if c.id in SHORT_WINDOWS:
        return _(SHORT_WINDOWS[c.id])
    if c.id.startswith("model:"):
        name = c.id[6:]
        for prefix in ("gemini-", "claude-", "gpt-"):
            name = name.removeprefix(prefix)
        return name
    return c.label or c.id


def window_title(c: Card) -> str:
    if c.id in WINDOW_NAMES:
        return _(WINDOW_NAMES[c.id])
    if c.id.startswith("model:"):
        return c.id[6:]
    return c.label or c.id


def clock(t: datetime) -> str:
    return t.astimezone().strftime("%H:%M")


def when(t: datetime, at: datetime | None = None) -> str:
    """A moment ahead: "14:20", "tomorrow 09:00" or "Sat 18:45"."""
    at = at or now()
    local = t.astimezone()
    days = (local.date() - at.astimezone().date()).days
    if days <= 0:
        return clock(local)
    if days == 1:
        return _("tomorrow {t}").format(t=clock(local))
    return f"{local.strftime('%a')} {clock(local)}"


def duration(seconds: float) -> str:
    seconds = int(seconds)
    h, m = seconds // 3600, seconds % 3600 // 60
    return f"{m}{_('m')}" if h == 0 else f"{h}{_('h')} {m}{_('m')}"


def reset_text(t: datetime, at: datetime | None = None) -> str:
    at = at or now()
    seconds = (t - at).total_seconds()
    if seconds <= 0:
        return _("resetting")
    if seconds > 2 * 86400:
        return _("resets {day}").format(day=when(t, at))
    return _("resets in {t}").format(t=duration(max(seconds, 60)))


def ago(t: datetime, at: datetime | None = None) -> str:
    minutes = max(0, round(((at or now()) - t).total_seconds() / 60))
    if minutes < 60:
        return _("{n} min ago").format(n=minutes)
    if minutes < 2880:
        return _("{n} h ago").format(n=round(minutes / 60))
    return _("{n} d ago").format(n=round(minutes / 1440))


def tool_sentence(cards: list[Card], at: datetime | None = None) -> tuple[str, str]:
    """The one sentence a tool page opens with, and its tone: "", "warn" or "over"."""
    real = [c for c in cards if c.real]
    full = next((c for c in real if c.used >= 100), None)
    if full:
        text = _("Limit reached · back {t}").format(t=when(full.resets, at)) if full.resets else _("Limit reached")
        return text, "over"
    heading = next((c for c in real if c.pace and c.pace.exhausts_at and c.pace.risk != "healthy"), None)
    if heading:
        return _("{w} runs out ~{t}").format(w=window_title(heading), t=when(heading.pace.exhausts_at, at)), "warn"
    if real:
        left = max(0.0, 100 - max(c.used for c in real))
        text = _("{p} left · plenty of room") if left >= 50 else _("{p} left · lasts to the reset")
        return text.format(p=percent(left)), ""
    return (_("Estimates only") if cards else _("No limit reading yet")), ""


def tempo(c: Card, at: datetime | None = None) -> int | None:
    """How far use runs ahead of the clock in a window of known length: +12 means 12 points ahead."""
    if not c.minutes or not c.resets:
        return None
    elapsed = 1 - (c.resets - (at or now())).total_seconds() / (c.minutes * 60)
    if elapsed <= 0.05 or elapsed > 1:
        return None
    return round(c.used - elapsed * 100)


def limit_alerts(snapshot: Snapshot, told: set[str]) -> list[tuple[str, str, int]]:
    """Measured readings at 80 % and 100 % not told yet: once per window, level and reset.
    Plan estimates and stale readings never alert."""
    due = []
    for limit in snapshot.limits:
        if limit.source == "plan":
            continue
        for w in limit.windows:
            if w.confidence != "measured":
                continue
            level = 100 if w.used_percent >= 100 else 80 if w.used_percent >= 80 else 0
            if not level:
                continue
            key = f"{limit.id}/{w.id}/{w.resets_at.isoformat() if w.resets_at else ''}/{level}"
            if key in told:
                continue
            told.add(key)
            due.append((limit.id, w.id, level))
    return due


def project_name(name: str | None) -> str:
    return _("Home folder") if not name or name == "~" else name


def window_spend_start(x: WindowSpend, first: bool) -> str:
    return _("Now") if first else f"{x.start.astimezone().strftime('%a')} {clock(x.start)}"


def since(t: datetime, at: datetime | None = None) -> float:
    return max(0.0, ((at or now()) - t).total_seconds())
