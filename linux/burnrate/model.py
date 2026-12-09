"""NDJSON contract with burnrate-core (docs/API.md).

Change it together with core/internal/model, UsageCore/Snapshot.swift and
core/testdata/snapshot-v1.json.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass, field
from datetime import datetime

_NS_RE = re.compile(r"\.(\d{6})\d+")


def _parse_ts(raw: str) -> datetime:
    """Parses RFC3339 timestamps with `Z` and nanosecond fractions on Python 3.10+."""
    s = raw[:-1] + "+00:00" if raw.endswith("Z") else raw
    s = _NS_RE.sub(r".\1", s)
    return datetime.fromisoformat(s)

VERSION = 1
PERIOD_IDS = ("today", "week", "month", "year", "all")
LAST30 = "last30"  # rolling 30 days; shown only when turned on


@dataclass(frozen=True)
class Tokens:
    input: int
    output: int
    cache_read: int
    cache_write: int
    reasoning: int
    total: int

    @classmethod
    def from_json(cls, d: dict) -> Tokens:
        return cls(d["input"], d["output"], d["cache_read"], d["cache_write"], d["reasoning"], d["total"])


@dataclass(frozen=True)
class ProviderTotal:
    id: str
    cost: float
    unpriced_tokens: int
    tokens: Tokens
    active_s: int
    sessions: int
    share: float
    top_model: str | None

    @classmethod
    def from_json(cls, d: dict) -> ProviderTotal:
        return cls(d["id"], d["cost"], d["unpriced_tokens"], Tokens.from_json(d["tokens"]),
                   d["active_s"], d["sessions"], d["share"], d["top_model"])


@dataclass(frozen=True)
class ProjectTotal:
    name: str
    cost: float
    unpriced_tokens: int
    tokens: int
    providers: tuple[str, ...]

    @classmethod
    def from_json(cls, d: dict) -> ProjectTotal:
        return cls(d["name"], d["cost"], d["unpriced_tokens"], d["tokens"], tuple(d.get("providers") or ()))


@dataclass(frozen=True)
class Period:
    start: str | None
    cost: float
    unpriced_tokens: int
    tokens: Tokens
    active_s: int
    sessions: int
    by_provider: tuple[ProviderTotal, ...]
    projects: tuple[ProjectTotal, ...] = ()
    forecast: float | None = None  # month only: cost at the pace so far, to the month's end

    @classmethod
    def from_json(cls, d: dict) -> Period:
        return cls(d["start"], d["cost"], d["unpriced_tokens"], Tokens.from_json(d["tokens"]),
                   d["active_s"], d["sessions"],
                   tuple(ProviderTotal.from_json(p) for p in d["by_provider"]),
                   tuple(ProjectTotal.from_json(p) for p in d.get("by_project") or ()),
                   d.get("forecast"))


@dataclass(frozen=True)
class DayEntry:
    cost: float
    tokens: int
    active_s: int


@dataclass(frozen=True)
class Day:
    date: str
    providers: dict[str, DayEntry]

    @classmethod
    def from_json(cls, d: dict) -> Day:
        return cls(d["date"], {k: DayEntry(v["cost"], v["tokens"], v["active_s"])
                               for k, v in d["providers"].items()})


@dataclass(frozen=True)
class Rates:
    """USD exchange rates from the European Central Bank, as the core downloaded them."""
    date: str
    rates: dict[str, float]


@dataclass(frozen=True)
class Pace:
    """A projection, never a reading: the peak before the reset and its band."""
    projected_percent: float
    risk: str  # healthy, at_risk or over
    exhausts_at: datetime | None

    @classmethod
    def from_json(cls, d: dict | None) -> Pace | None:
        if not d:
            return None
        return cls(float(d["projected_percent"]), d["risk"],
                   _parse_ts(d["exhausts_at"]) if d.get("exhausts_at") else None)


@dataclass(frozen=True)
class WindowSpend:
    """What the logs here spent in one limit window, at API rates."""
    start: datetime
    end: datetime
    cost: float
    tokens: int
    unpriced_tokens: int

    @classmethod
    def from_json(cls, d: dict) -> WindowSpend:
        return cls(_parse_ts(d["start"]), _parse_ts(d["end"]), float(d["cost"]), int(d["tokens"]),
                   int(d["unpriced_tokens"]))


@dataclass(frozen=True)
class LimitWindow:
    """One limit: session, weekly or monthly by length, m<minutes>, or model:<name> (Antigravity)."""
    id: str
    label: str
    minutes: int | None
    used_percent: float
    resets_at: datetime | None
    confidence: str  # measured; stale once the window started over; derived for a plan estimate
    pace: Pace | None = None
    spend: tuple[WindowSpend, ...] = ()  # the running window first, then the ones before it

    @property
    def stale(self) -> bool:
        return self.confidence == "stale"


@dataclass(frozen=True)
class Limit:
    """One tool's limits measured on this machine (status line hook or the tool's logs) or
    estimated from the plan the user picked (source "plan")."""
    id: str
    source: str  # statusline, logs or plan
    plan: str | None
    observed_at: datetime
    windows: tuple[LimitWindow, ...]

    @classmethod
    def from_json(cls, d: dict) -> Limit:
        return cls(d["id"], d["source"], d.get("plan"), _parse_ts(d["observed_at"]), tuple(
            LimitWindow(w["id"], w["label"], w.get("minutes"), float(w["used_percent"]),
                        _parse_ts(w["resets_at"]) if w.get("resets_at") else None, w["confidence"],
                        Pace.from_json(w.get("pace")),
                        tuple(WindowSpend.from_json(x) for x in w.get("spend") or ()))
            for w in d.get("windows") or ()))


@dataclass(frozen=True)
class Burst:
    """The last hour of one tool's sub-agent work, factor times the user's median agent hour."""
    provider: str
    since: datetime
    tokens: int
    cost: float
    unpriced_tokens: int
    factor: float

    @classmethod
    def from_json(cls, d: dict) -> Burst:
        return cls(d["provider"], _parse_ts(d["since"]), int(d["tokens"]), float(d["cost"]),
                   int(d["unpriced_tokens"]), float(d["factor"]))


@dataclass(frozen=True)
class RecentSession:
    """One recent session folded to a row; model is the one that used the most tokens."""
    provider: str
    project: str | None
    model: str | None
    started_at: datetime
    last_at: datetime
    tokens: int
    cost: float
    unpriced_tokens: int

    @classmethod
    def from_json(cls, d: dict) -> RecentSession:
        return cls(d["provider"], d.get("project"), d.get("model"), _parse_ts(d["started_at"]),
                   _parse_ts(d["last_at"]), int(d["tokens"]), float(d["cost"]), int(d["unpriced_tokens"]))


@dataclass(frozen=True)
class Snapshot:
    v: int
    generated_at: datetime
    currency: str
    scan_state: str
    scan_progress: float
    periods: dict[str, Period]
    daily: tuple[Day, ...]
    unpriced_models: tuple[str, ...]
    sources: dict[str, str]
    files: dict[str, int] = field(default_factory=dict)
    skipped: dict[str, int] = field(default_factory=dict)
    fx: Rates | None = None
    limits: tuple[Limit, ...] = ()
    burst: Burst | None = None
    recent: tuple[RecentSession, ...] = ()
    # Spend of the network quota's windows: provider → window id → newest first.
    quota_spend: dict[str, dict[str, tuple[WindowSpend, ...]]] = field(default_factory=dict)

    @classmethod
    def from_json(cls, d: dict) -> Snapshot:
        if d.get("v") != VERSION:
            raise ValueError(f"unsupported snapshot version {d.get('v')!r}")
        return cls(
            v=d["v"],
            generated_at=_parse_ts(d["generated_at"]),
            currency=d["currency"],
            scan_state=d["scan"]["state"],
            scan_progress=d["scan"]["progress"],
            periods={k: Period.from_json(p) for k, p in d["periods"].items()},
            daily=tuple(Day.from_json(x) for x in d["daily"]),
            unpriced_models=tuple(d["coverage"]["unpriced_models"]),
            sources=dict(d["coverage"]["sources"]),
            files=dict(d["coverage"].get("files") or {}),
            skipped=dict(d["coverage"].get("skipped") or {}),
            fx=Rates(d["fx"]["date"], dict(d["fx"]["rates"])) if d.get("fx") else None,
            limits=tuple(Limit.from_json(x) for x in d.get("limits") or ()),
            burst=Burst.from_json(d["burst"]) if d.get("burst") else None,
            recent=tuple(RecentSession.from_json(x) for x in d.get("recent_sessions") or ()),
            quota_spend=_quota_spend(d.get("quota_spend") or ()),
        )


@dataclass(frozen=True)
class LiveSession:
    provider: str
    project: str
    state: str
    started_at: datetime
    last_event_at: datetime
    branch: str | None = None
    client: str | None = None

    @property
    def working(self) -> bool:
        return self.state == "working"


@dataclass(frozen=True)
class TurnDone:
    provider: str
    project: str
    duration_s: int


@dataclass(frozen=True)
class Problem:
    source: str
    message: str


@dataclass(frozen=True)
class QuotaWindow:
    id: str
    label: str
    used_percent: float
    resets_at: datetime | None


@dataclass(frozen=True)
class QuotaProvider:
    id: str
    state: str  # ok, missing, expired, limited, error
    error: str | None
    plan: str | None
    windows: tuple[QuotaWindow, ...]

    @property
    def shown(self) -> tuple[QuotaWindow, ...]:
        """Windows worth showing: used at all, or with a reset time."""
        return tuple(w for w in self.windows if w.used_percent > 0 or w.resets_at)


@dataclass(frozen=True)
class QuotaReport:
    fetched_at: datetime
    providers: tuple[QuotaProvider, ...]

    @classmethod
    def from_json(cls, d: dict) -> QuotaReport:
        def when(v):
            return _parse_ts(v) if v else None
        return cls(_parse_ts(d["fetched_at"]), tuple(
            QuotaProvider(p["id"], p["state"], p.get("error"), p.get("plan"), tuple(
                QuotaWindow(w["id"], w["label"], float(w["used_percent"]), when(w.get("resets_at")))
                for w in p.get("windows") or ()))
            for p in d["providers"]))


Event = Snapshot | list[LiveSession] | TurnDone | Problem | QuotaReport


def parse_event(line: str | bytes) -> Event | None:
    """Decodes one line of `burnrate-core watch`; unknown types and bad lines give None."""
    try:
        d = json.loads(line)
        kind = d.get("type")
        if kind == "snapshot":
            return Snapshot.from_json(d)
        if kind == "activity":
            return [LiveSession(s["provider"], s["project"], s["state"],
                                _parse_ts(s["started_at"]), _parse_ts(s["last_event_at"]),
                                s.get("branch") or None, s.get("client") or None)
                    for s in d["sessions"]]
        if kind == "done":
            return TurnDone(d["provider"], d["project"], int(d["duration_s"]))
        if kind == "error":
            return Problem(d["source"], d["message"])
        if kind == "quota":
            return QuotaReport.from_json(d)
    except (ValueError, KeyError, TypeError, AttributeError):
        return None
    return None


def _quota_spend(rows) -> dict[str, dict[str, tuple[WindowSpend, ...]]]:
    out: dict[str, dict[str, tuple[WindowSpend, ...]]] = {}
    for r in rows:
        out.setdefault(r["provider"], {})[r["window"]] = tuple(WindowSpend.from_json(x) for x in r.get("spend") or ())
    return out
