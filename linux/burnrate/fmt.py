"""Number formats and chart series, matching UsageCore/Format.swift and Chart.swift."""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import date, timedelta

from .model import Day

PROVIDERS = ("claude", "codex", "antigravity", "gemini", "copilot")
NAMES = {"claude": "Claude", "codex": "Codex", "antigravity": "Antigravity", "gemini": "Gemini CLI", "copilot": "Copilot"}
COLORS = {                                   # same as the macOS app (Vice City neon)
    "claude": (1.0, 0.541, 0.361),           # #FF8A5C
    "codex": (0.616, 0.549, 1.0),            # #9D8CFF
    "antigravity": (0.310, 0.890, 0.722),    # #4FE3B8
    "gemini": (0.435, 0.714, 1.0),           # #6FB6FF
    "copilot": (0.949, 0.757, 0.306),        # #F2C14E
}


SYMBOLS = {"USD": "$", "EUR": "€", "TRY": "₺"}


@dataclass(frozen=True)
class Currency:
    """How to show a USD amount: in `code`, at `rate` per US dollar."""
    code: str = "USD"
    rate: float = 1.0

    @property
    def symbol(self) -> str:
        return SYMBOLS.get(self.code, self.code + " ")


USD = Currency()


def provider_name(pid: str) -> str:
    return NAMES.get(pid, pid.capitalize())


def money(usd: float, decimal: str = ".", cur: Currency = USD) -> str:
    """$1,523 from 1,000 up, $12.40 below, converted to `cur`. Turkish swaps the separators."""
    v = usd * cur.rate
    text = f"{v:,.0f}" if abs(v) >= 1000 else f"{v:,.2f}"
    if decimal == ",":
        text = text.replace(",", "\0").replace(".", ",").replace("\0", ".")
    return cur.symbol + text


def tokens(n: int, decimal: str = ".") -> str:
    for size, suffix in ((1e9, "B"), (1e6, "M"), (1e3, "K")):
        if n >= size:
            scaled = n / size
            text = f"{scaled:.0f}" if scaled >= 100 else f"{scaled:.1f}".rstrip("0").rstrip(".")
            return text.replace(".", decimal) + suffix
    return str(n)


def duration(seconds: int, hour: str = "h", minute: str = "m") -> str:
    h, m = seconds // 3600, seconds % 3600 // 60
    return f"{m}{minute}" if h == 0 else f"{h}{hour} {m}{minute}"


@dataclass
class Bar:
    key: str                    # "2026-12-03" or "2026-12"
    day: date
    costs: dict[str, float] = field(default_factory=dict)
    tokens: dict[str, int] = field(default_factory=dict)

    @property
    def cost(self) -> float:
        return sum(self.costs.values())


def bars(period: str, daily: tuple[Day, ...] | list[Day], today: date) -> list[Bar]:
    """Daily bars for today (last 14 days), week (from Monday), month and 30 days; monthly for year and all."""
    by_date = {d.date: d for d in daily}
    if period in ("year", "all"):
        months: dict[str, Bar] = {}
        for d in daily:
            day = date.fromisoformat(d.date)
            if period == "year" and day.year != today.year:
                continue
            key = f"{day.year:04d}-{day.month:02d}"
            bar = months.setdefault(key, Bar(key, day.replace(day=1)))
            for p, e in d.providers.items():
                bar.costs[p] = bar.costs.get(p, 0) + e.cost
                bar.tokens[p] = bar.tokens.get(p, 0) + e.tokens
        first = date(today.year, 1, 1) if period == "year" else min((b.day for b in months.values()), default=today)
        out, m = [], first.replace(day=1)
        while m <= today:
            key = f"{m.year:04d}-{m.month:02d}"
            out.append(months.get(key, Bar(key, m)))
            m = (m.replace(day=28) + timedelta(days=4)).replace(day=1)
        return out
    if period == "month":
        start = today.replace(day=1)
    elif period == "last30":
        start = today - timedelta(days=29)
    elif period == "week":
        start = today - timedelta(days=today.weekday())
    else:
        start = today - timedelta(days=13)
    out, d = [], start
    while d <= today:
        entry = by_date.get(d.isoformat())
        out.append(Bar(d.isoformat(), d,
                       {p: e.cost for p, e in entry.providers.items()} if entry else {},
                       {p: e.tokens for p, e in entry.providers.items()} if entry else {}))
        d += timedelta(days=1)
    return out


def budget_level(used: float, limit: float) -> int:
    """0 below 80 %, 80 from 80 %, 100 once the limit is reached; 0 when there is no limit."""
    if limit <= 0:
        return 0
    return 100 if used >= limit else 80 if used >= 0.8 * limit else 0


def reset_in(seconds: float, hour: str = "h", minute: str = "m") -> str:
    return duration(int(max(seconds, 60)), hour, minute)


def subscription_fee(monthly: float, start: str | None, today: date, fallback_start: str | None = None) -> float:
    """The monthly fee scaled to the days elapsed in the period (30.44 days per month)."""
    if monthly <= 0:
        return 0.0
    effective = start or fallback_start
    first = date.fromisoformat(effective) if effective else today
    return monthly * ((today - first).days + 1) / 30.44


EN_VERBS = (
    "Accomplishing…", "Alchemizing…", "Bamboozling…", "Befuddling…", "Booping…",
    "Brewing…", "Calibrating…", "Cogitating…", "Combobulating…", "Concocting…",
    "Crunching…", "Crystallizing…", "Deliberating…", "Discombobulating…", "Distilling…",
    "Flibbertigibbeting…", "Frolicking…", "Gallivanting…", "Harmonizing…", "Hullaballooing…",
    "Improvising…", "Juggling…", "Lollygagging…", "Marinating…", "Mulling…",
    "Noodling…", "Orchestrating…", "Percolating…", "Polishing…", "Pondering…",
    "Pontificating…", "Puzzling…", "Recombobulating…", "Reticulating…", "Ruminating…",
    "Schlepping…", "Simmering…", "Spelunking…", "Sublimating…", "Transmuting…",
)

TR_VERBS = (
    "Demliyor…", "Fokurduyor…", "Harmanlıyor…", "Kurcalıyor…", "Çalkalıyor…",
    "Damıtıyor…", "Yoğuruyor…", "Tıngırdatıyor…", "Kafa yoruyor…", "İnce eliyor…",
    "Sık dokuyor…", "Kıvama getiriyor…", "Düğümlüyor…", "Çözümlüyor…", "Bileyliyor…",
    "Törpülüyor…", "Köpürtüyor…", "Kurguluyor…", "Kıvılcımlıyor…", "Filizlendiriyor…",
    "Kristalleştiriyor…", "Pişiriyor…", "Süzüyor…", "Parlatıyor…", "Rötuşluyor…",
    "Derinlere dalıyor…", "Mırıldanıyor…", "Tartıp biçiyor…", "Ayar çekiyor…", "Sihir karıştırıyor…",
    "İlham topluyor…", "Zihin yürütüyor…", "Tüttürüyor…", "Örüyor…", "Karıştırıyor…",
    "Cila atıyor…", "Isıtıyor…", "Şekillendiriyor…", "Eşeliyor…", "Tasarlıyor…",
)


def working_verb(started_ts: float, now_ts: float, lang: str) -> str:
    verbs = TR_VERBS if lang == "tr" else EN_VERBS
    elapsed_s = max(0, int(now_ts - started_ts))
    seed = abs(int(started_ts))
    return verbs[(seed + elapsed_s // 4) % len(verbs)]


def elapsed_clock(seconds: int) -> str:
    total = max(0, int(seconds))
    if total >= 3600:
        return f"{total // 3600}:{(total % 3600) // 60:02d}:{total % 60:02d}"
    return f"{total // 60}:{total % 60:02d}"


def working_menu_label(
    base: str,
    show_text: bool,
    show_timer: bool,
    started_ts: float | None,
    now_ts: float,
    lang: str,
) -> str:
    if started_ts is None or (not show_text and not show_timer):
        return base
    parts = []
    if show_text:
        parts.append(working_verb(started_ts, now_ts, lang))
    if show_timer:
        parts.append(elapsed_clock(int(now_ts - started_ts)))
    live = " ".join(parts)
    return f"{base} · {live}" if base else live
