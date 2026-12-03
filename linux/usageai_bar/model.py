"""NDJSON contract with usageai-core (docs/API.md).

Change it together with core/internal/model, UsageCore/Snapshot.swift and
core/testdata/snapshot-v1.json.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime

VERSION = 1
PERIOD_IDS = ("today", "week", "month", "year", "all")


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
class Period:
    start: str | None
    cost: float
    unpriced_tokens: int
    tokens: Tokens
    active_s: int
    sessions: int
    by_provider: tuple[ProviderTotal, ...]

    @classmethod
    def from_json(cls, d: dict) -> Period:
        return cls(d["start"], d["cost"], d["unpriced_tokens"], Tokens.from_json(d["tokens"]),
                   d["active_s"], d["sessions"],
                   tuple(ProviderTotal.from_json(p) for p in d["by_provider"]))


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

    @classmethod
    def from_json(cls, d: dict) -> Snapshot:
        if d.get("v") != VERSION:
            raise ValueError(f"unsupported snapshot version {d.get('v')!r}")
        return cls(
            v=d["v"],
            generated_at=datetime.fromisoformat(d["generated_at"]),
            currency=d["currency"],
            scan_state=d["scan"]["state"],
            scan_progress=d["scan"]["progress"],
            periods={k: Period.from_json(p) for k, p in d["periods"].items()},
            daily=tuple(Day.from_json(x) for x in d["daily"]),
            unpriced_models=tuple(d["coverage"]["unpriced_models"]),
            sources=dict(d["coverage"]["sources"]),
        )
