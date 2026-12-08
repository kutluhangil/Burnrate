"""The macOS panel's glow-widgets pieces: the header with its typing editor, the sunset total with
the budget arc, the two stat cards, the sessions card and the light that sweeps down on opening."""

from __future__ import annotations

import math
from collections.abc import Callable
from datetime import datetime
from html import escape

import cairo
from gi.repository import Adw, GLib, Gtk

from .. import fmt
from ..i18n import _
from ..model import LiveSession, Period
from .theme import AQUA, LILAC, MINT, NEON_PINK, OVER, SUNSET, YELLOW, chip, ease, glow_card, reduce_motion, \
    rounded, tile

GREY = (0.6, 0.6, 0.6)


def _hex(c: tuple[float, float, float]) -> str:
    return "#" + "".join(f"{round(v * 255):02x}" for v in c)


def _mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def smooth_path(cr, points: list[tuple[float, float]]) -> None:
    """A Catmull-Rom curve through the points whose control points stay between each pair's
    heights, so it never overshoots the data."""
    cr.move_to(*points[0])
    for i in range(1, len(points)):
        p0, p1, p2 = points[max(i - 2, 0)], points[i - 1], points[i]
        p3 = points[min(i + 1, len(points) - 1)]
        lo, hi = min(p1[1], p2[1]), max(p1[1], p2[1])

        def clamp(v):
            return min(max(v, lo), hi)

        cr.curve_to(p1[0] + (p2[0] - p0[0]) / 6, clamp(p1[1] + (p2[1] - p0[1]) / 6),
                    p2[0] - (p3[0] - p1[0]) / 6, clamp(p2[1] - (p3[1] - p1[1]) / 6), *p2)


def _animate(widget: Gtk.Widget, ms: int, delay_ms: int, setter: Callable[[float], None]) -> None:
    if reduce_motion():
        setter(1.0)
        return
    setter(0.0)
    anim = Adw.TimedAnimation.new(widget, 0, 1, ms, Adw.CallbackAnimationTarget.new(setter))
    anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
    GLib.timeout_add(delay_ms, lambda: (anim.play(), False)[1])


# Header ------------------------------------------------------------------------------------------

def wordmark() -> Gtk.Label:
    """"Burnrate" lit letter by letter from neon pink through sunset to lilac."""
    text = "Burnrate"
    stops = [NEON_PINK, SUNSET, LILAC]
    parts = []
    for i, ch in enumerate(text):
        t = i / (len(text) - 1) * (len(stops) - 1)
        k = min(int(t), len(stops) - 2)
        parts.append(f'<span foreground="{_hex(_mix(stops[k], stops[k + 1], t - k))}">{ch}</span>')
    return Gtk.Label(use_markup=True, label="".join(parts), xalign=0, css_classes=["wordmark"])


def idle_pill() -> Gtk.Box:
    pill = Gtk.Box(spacing=6, css_classes=["idle-pill"], valign=Gtk.Align.CENTER)
    pill.append(Gtk.Image(icon_name="weather-clear-night-symbolic", pixel_size=11))
    pill.append(Gtk.Label(label=_("Idle")))
    return pill


# Made-up code the pill types (no prompt text is read): (text, colour) pieces per line.
KEYWORD, NAME, VALUE, CALL = NEON_PINK, LILAC, AQUA, YELLOW
TEXT, COMMENT = (0.98, 0.97, 1.0), (0.98, 0.97, 1.0, 0.44)
CODE = [
    [("func ", KEYWORD), ("burn", NAME), ("(tokens) {", TEXT)],
    [("  let ", KEYWORD), ("rate", NAME), (" = spend / hr", TEXT)],
    [("  if ", KEYWORD), ("rate", NAME), (" > ", TEXT), ("limit", VALUE), (" {", TEXT)],
    [("    glow", CALL), ("(.", TEXT), ("neon", VALUE), (")", TEXT)],
    [("  }", TEXT)],
    [("  return ", KEYWORD), ("rate", NAME)],
    [("}", TEXT)],
    [("// vice city nights", COMMENT)],
]
CODE_CPS = 18
CODE_PAUSE = 0.35


def _length(line) -> int:
    return sum(len(text) for text, _c in line)


_DURATIONS = [_length(line) / CODE_CPS + CODE_PAUSE for line in CODE]
_CYCLE = sum(_DURATIONS)


def code_frame(seconds: float) -> tuple[int, int]:
    """(line, characters typed) at a moment in the loop."""
    left = seconds % _CYCLE
    i = 0
    while left >= _DURATIONS[i]:
        left -= _DURATIONS[i]
        i = (i + 1) % len(CODE)
    return i, min(_length(CODE[i]), int(left * CODE_CPS))


def code_markup(line, count: int) -> str:
    out = []
    for text, color in line:
        if count <= 0:
            break
        part = text[:count]
        count -= len(part)
        alpha = f' alpha="{round(color[3] * 100)}%"' if len(color) == 4 else ""
        out.append(f'<span foreground="{_hex(color[:3])}"{alpha}>{escape(part)}</span>')
    return "".join(out)


class CodingPill(Gtk.Box):
    """A two-line editor that types a loop of made-up code with a blinking cursor while an AI works."""

    def __init__(self):
        super().__init__(spacing=7, css_classes=["code-pill"], valign=Gtk.Align.CENTER)
        lights = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3, valign=Gtk.Align.CENTER)
        for color in (NEON_PINK, SUNSET, AQUA):
            lights.append(_dot(color, 4))
        self.append(lights)
        lines = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, width_request=120, valign=Gtk.Align.CENTER)
        self.prev = Gtk.Label(xalign=0, use_markup=True, opacity=0.45, ellipsize=3, max_width_chars=22)
        self.cur = Gtk.Label(xalign=0, use_markup=True, ellipsize=3, max_width_chars=22)
        lines.append(self.prev)
        lines.append(self.cur)
        self.append(lines)
        self.set_tooltip_text(_("Working"))
        self._key = None
        self._show(0.9)
        if not reduce_motion():
            self.add_tick_callback(lambda _w, clock: self._show(clock.get_frame_time() / 1e6) or True)

    def _show(self, seconds: float) -> None:
        i, typed = code_frame(seconds)
        caret = int(seconds * 2.4) % 2 == 0 or typed < _length(CODE[i])
        if (i, typed, caret) == self._key:
            return
        self._key = (i, typed, caret)
        self.prev.set_markup(code_markup(CODE[(i - 1) % len(CODE)], 99))
        cursor = f'<span foreground="{_hex(AQUA)}">▌</span>' if caret else " "
        self.cur.set_markup(code_markup(CODE[i], typed) + cursor)


def header(working: LiveSession | None) -> Gtk.Box:
    box = Gtk.Box(spacing=10, margin_start=4, margin_end=4)
    text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
    text.append(wordmark())
    sub = f"{fmt.provider_name(working.provider)} · {working.project}" if working else \
        datetime.now().strftime("%A, %d %B")
    text.append(Gtk.Label(label=sub, xalign=0, ellipsize=2, css_classes=["caption", "dim-label"]))
    box.append(text)
    box.append(CodingPill() if working else idle_pill())
    return box


# Summary -----------------------------------------------------------------------------------------

class BudgetArc(Gtk.DrawingArea):
    """glow-widgets' golden-hour arc: a faint track, the spent part lit from yellow to pink, a white
    sun on its tip and a soft glow around the sun that breathes."""

    def __init__(self, progress: float, over: bool, animate: bool):
        super().__init__(content_height=36, hexpand=True)
        self.target = max(0.0, min(progress, 1.0))
        self.over = over
        self.shown = self.target
        self.breath = 1.0
        self.set_draw_func(self._draw)
        if animate:
            _animate(self, 1200, 200, self._set)
        if not reduce_motion():
            self.add_tick_callback(self._breathe)

    def _set(self, v: float) -> None:
        self.shown = self.target * v
        self.queue_draw()

    def _breathe(self, _w, clock) -> bool:
        self.breath = 0.7 + 0.3 * (0.5 - 0.5 * math.cos(clock.get_frame_time() / 1e6 / 3.6 * 2 * math.pi))
        self.queue_draw()
        return True

    @staticmethod
    def _curve(w, h):
        return (6, h - 4), (w / 2, -h * 0.55), (w - 6, h - 2)

    def _draw(self, _a, cr, w, h):
        p0, p1, p2 = self._curve(w, h)
        t = self.shown

        def lerp(a, b, k):
            return a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k

        sun = lerp(lerp(p0, p1, t), lerp(p1, p2, t), t)
        halo = cairo.RadialGradient(*sun, 0, *sun, 46)
        halo.add_color_stop_rgba(0, *YELLOW, 0.55 * self.breath)
        halo.add_color_stop_rgba(0.55, *SUNSET, 0.18 * self.breath)
        halo.add_color_stop_rgba(1, *SUNSET, 0)
        cr.set_source(halo)
        cr.paint()

        def quad(end, control):
            cr.move_to(*p0)
            c1 = (p0[0] + 2 / 3 * (control[0] - p0[0]), p0[1] + 2 / 3 * (control[1] - p0[1]))
            c2 = (end[0] + 2 / 3 * (control[0] - end[0]), end[1] + 2 / 3 * (control[1] - end[1]))
            cr.curve_to(*c1, *c2, *end)

        cr.set_line_width(6)
        cr.set_line_cap(1)
        cr.set_source_rgba(1, 1, 1, 0.16)
        quad(p2, p1)
        cr.stroke()
        if t > 0:
            lit = cairo.LinearGradient(0, 0, w, 0)
            for offset, color in ((0, YELLOW), (0.5, SUNSET), (1, NEON_PINK)):
                lit.add_color_stop_rgb(offset, *(OVER if self.over else color))
            cr.set_source(lit)
            quad(sun, lerp(p0, p1, t))  # de Casteljau split: the sun sits on the tip
            cr.stroke()
        cr.set_source_rgba(0, 0, 0, 0.3)
        cr.arc(sun[0], sun[1] + 1, 6, 0, 2 * math.pi)
        cr.fill()
        cr.set_source_rgb(1, 1, 1)
        cr.arc(*sun, 5.5, 0, 2 * math.pi)
        cr.fill()


def summary(cost: Gtk.Label, budget: float, spent: float, money, scanning: str | None,
            animate: bool, forecast: float | None = None) -> Gtk.Overlay:
    """The total on a sunset card; with a budget, a sun climbs an arc as the money is spent."""
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
    estimate = chip(_("API equivalent"))
    estimate.set_tooltip_text(_("Estimated from list prices, not a bill."))
    estimate.set_valign(Gtk.Align.CENTER)
    estimate.set_hexpand(True)
    estimate.set_halign(Gtk.Align.END)
    row = Gtk.Box(spacing=8)
    if parent := cost.get_parent():
        parent.remove(cost)
    row.append(cost)
    row.append(estimate)
    box.append(row)
    if budget > 0:
        used = spent / budget
        box.append(BudgetArc(used, used >= 1, animate))
        labels = Gtk.Box()
        labels.append(Gtk.Label(label=_("{p}% of budget").format(p=round(used * 100)).upper(), hexpand=True, xalign=0,
                                css_classes=["arc-used", "numeric", *(["over"] if used >= 1 else [])]))
        labels.append(Gtk.Label(label=_("Limit {amount}").format(amount=money(budget)).upper(),
                                css_classes=["arc-limit", "numeric"]))
        box.append(labels)
    if forecast is not None:  # month only: where the month ends at this pace
        pace = Gtk.Label(label=_("At this pace ≈ {amount} by month end").format(amount=money(forecast)),
                         xalign=0, css_classes=["caption", "numeric", *(["over"] if 0 < budget < forecast else [])])
        pace.set_tooltip_text(_("This month's cost so far, carried to the month's end at the same daily pace."))
        box.append(pace)
    if scanning:
        box.append(Gtk.Label(label=scanning, xalign=0, css_classes=["caption"]))
    return glow_card("sunset", box)


# Stat cards --------------------------------------------------------------------------------------

class Sparkline(Gtk.DrawingArea):
    """A smooth line over a soft fill that draws itself from left to right."""

    def __init__(self, values: list[float], color, animate: bool):
        super().__init__(content_height=22, hexpand=True)
        self.values = values
        self.color = color
        self.shown = 1.0
        self.set_draw_func(self._draw)
        if animate:
            _animate(self, 1600, 300, self._set)

    def _set(self, v: float) -> None:
        self.shown = v
        self.queue_draw()

    def _draw(self, _a, cr, w, h):
        if len(self.values) < 2 or self.shown <= 0:
            return
        top = max(max(self.values), 1e-9)
        pts = [(w * i / (len(self.values) - 1), h - 2 - (h - 4) * v / top) for i, v in enumerate(self.values)]
        cr.rectangle(0, -4, w * self.shown, h + 8)
        cr.clip()
        smooth_path(cr, pts)
        cr.line_to(pts[-1][0], h)
        cr.line_to(0, h)
        cr.close_path()
        fill = cairo.LinearGradient(0, 0, 0, h)
        fill.add_color_stop_rgba(0, *self.color, 0.32)
        fill.add_color_stop_rgba(1, *self.color, 0)
        cr.set_source(fill)
        cr.fill()
        smooth_path(cr, pts)
        cr.set_line_width(1.8)
        cr.set_line_cap(1)
        cr.set_source_rgb(*self.color)
        cr.stroke()


class Shares(Gtk.DrawingArea):
    """Each tool's share of the active time as lit capsules side by side."""

    def __init__(self, shares: list[tuple[tuple[float, float, float], float]], animate: bool):
        super().__init__(content_height=5, hexpand=True, margin_top=9, margin_bottom=8)
        self.shares = shares
        self.shown = 1.0
        self.set_draw_func(self._draw)
        if animate:
            _animate(self, 800, 250, self._set)

    def _set(self, v: float) -> None:
        self.shown = v
        self.queue_draw()

    def _draw(self, _a, cr, w, h):
        x = 0.0
        room = w - 2 * max(len(self.shares) - 1, 0)
        for color, share in self.shares:
            width = max(3.0, room * share * self.shown)
            cr.set_source_rgb(*color)
            rounded(cr, x, 0, width, h)
            cr.fill()
            x += width + 2


def _stat(style: str, icon: str, caption: str, value: Gtk.Label, footer: Gtk.Widget) -> Gtk.Overlay:
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3, hexpand=True)
    head = Gtk.Box(css_classes=["stat-label"])
    head.append(Gtk.Label(label=caption.upper(), xalign=0, hexpand=True, ellipsize=3))
    head.append(Gtk.Image(icon_name=icon, pixel_size=11))
    box.append(head)
    value.add_css_class("stat-value")
    value.add_css_class("numeric")
    box.append(value)
    box.append(footer)
    card = glow_card(style, box)
    card.set_hexpand(True)
    return card


def stats(period: Period, series: list[float], tokens: Callable[[int], str], duration: Callable[[int], str],
          animate: bool) -> Gtk.Box:
    """Tokens on a mint card with a line that draws itself; active time and sessions on a coral
    card with each tool's share of the time."""
    total = period.tokens.total
    value = Gtk.Label(label=tokens(total), xalign=0)
    if animate:
        _animate(value, 1100, 0, lambda v: value.set_label(tokens(round(total * v))))
    active = sum(p.active_s for p in period.by_provider) or 1
    shares = [(fmt.COLORS.get(p.id, GREY), p.active_s / active) for p in period.by_provider]
    sessions = (_("{n} session") if period.sessions == 1 else _("{n} sessions")).format(n=period.sessions)
    row = Gtk.Box(spacing=10, homogeneous=True)
    row.append(_stat("mint", "view-grid-symbolic", _("Tokens"), value, Sparkline(series, MINT, animate)))
    row.append(_stat("coral", "alarm-symbolic", sessions, Gtk.Label(label=duration(period.active_s), xalign=0),
                     Shares(shares, animate)))
    return row


# Sessions ----------------------------------------------------------------------------------------

def client_label(s: LiveSession) -> str:
    c = (s.client or "").lower()
    if not c:
        return fmt.provider_name(s.provider)
    if c == "cli":
        return "CLI"
    for key, name in (("vscode", "VS Code"), ("jetbrains", "JetBrains"), ("desktop", "Desktop"),
                      ("sdk", "SDK"), ("web", "Web")):
        if key in c:
            return name
    rest = c.removeprefix("claude-")
    return rest[:1].upper() + rest[1:]


def _dot(color, size: int, ring: bool = False) -> Gtk.DrawingArea:
    """A coloured dot; `ring` adds a pulse ring around it (a working session)."""
    area = Gtk.DrawingArea(content_width=size * 3 if ring else size, content_height=size * 3 if ring else size,
                           valign=Gtk.Align.CENTER)
    pulse = [0.0]

    def draw(_a, cr, w, h):
        cx, cy = w / 2, h / 2
        if ring:
            cr.set_source_rgba(*color, 0.8 * (1 - pulse[0]))
            cr.set_line_width(1.2)
            cr.arc(cx, cy, size / 2 * (1 + 1.4 * pulse[0]), 0, 2 * math.pi)
            cr.stroke()
        cr.set_source_rgb(*color)
        cr.arc(cx, cy, size / 2, 0, 2 * math.pi)
        cr.fill()

    def tick(_w, clock):
        pulse[0] = (clock.get_frame_time() / 1e6 / 1.4) % 1
        area.queue_draw()
        return True

    area.set_draw_func(draw)
    if ring and not reduce_motion():
        area.add_tick_callback(tick)
    return area


def sessions_card(sessions: list[LiveSession], opened: set[str], duration: Callable[[int], str]) -> Gtk.Overlay | None:
    """Open sessions, as in Claude Status Bar: working first, then the ones waiting for you (listed
    for 10 minutes). A row opens to show the tool and its times. No prompt text is read."""
    if not sessions:
        return None
    ordered = sorted(sessions, key=lambda s: (not s.working, -s.last_event_at.timestamp()))
    card, body = tile("night", "utilities-terminal-symbolic", _("Sessions"), chip(str(len(sessions))))
    body.set_spacing(6)
    now = datetime.now().astimezone()
    for s in ordered[:6]:
        key = f"{s.provider}/{s.project}/{s.started_at.isoformat()}"
        since = s.started_at if s.working else s.last_event_at
        elapsed = duration(int(max(0, (now - since).total_seconds())))
        row = Gtk.Box(spacing=7)
        chevron = Gtk.Image(icon_name="pan-down-symbolic" if key in opened else "pan-end-symbolic",
                            pixel_size=9, css_classes=["dim-label"])
        row.append(chevron)
        row.append(_dot(AQUA if s.working else _mix(fmt.COLORS.get(s.provider, GREY), (0, 0, 0), 0.25), 7, s.working))
        # The project keeps its width (up to 14 characters); the branch gives way first.
        row.append(Gtk.Label(label=s.project, css_classes=["heading"], ellipsize=3, xalign=0,
                             width_chars=min(len(s.project), 14), max_width_chars=16))
        if s.branch:
            row.append(Gtk.Label(label=f"·  {s.branch}", css_classes=["caption", "dim-label"], ellipsize=3,
                                 max_width_chars=14))
        row.append(Gtk.Box(hexpand=True))
        row.append(chip(client_label(s), *(["live"] if s.working else [])))
        row.append(Gtk.Label(label=elapsed if s.working else _("idle {t}").format(t=elapsed),
                             css_classes=["numeric", *([] if s.working else ["dim-label"])]))
        grid = Gtk.Grid(column_spacing=14, row_spacing=3, margin_start=30, margin_top=4, css_classes=["session-detail"])
        pairs = [(_("Tool"), fmt.provider_name(s.provider)), (_("Started"), s.started_at.astimezone().strftime("%H:%M")),
                 (_("Last activity"), s.last_event_at.astimezone().strftime("%H:%M"))]
        for i, (name, value) in enumerate(pairs):
            grid.attach(Gtk.Label(label=name, xalign=0, css_classes=["dim-label"]), 0, i, 1, 1)
            grid.attach(Gtk.Label(label=value, xalign=0, css_classes=["numeric"]), 1, i, 1, 1)
        details = Gtk.Revealer(child=grid, reveal_child=key in opened,
                               transition_type=Gtk.RevealerTransitionType.SLIDE_DOWN, transition_duration=250)
        wrap = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        wrap.append(row)
        wrap.append(details)

        def toggle(*_a, key=key, details=details, chevron=chevron):
            opened.symmetric_difference_update({key})
            details.set_reveal_child(key in opened)
            chevron.set_from_icon_name("pan-down-symbolic" if key in opened else "pan-end-symbolic")

        click = Gtk.GestureClick()
        click.connect("released", toggle)
        row.add_controller(click)
        row.set_cursor_from_name("pointer")
        body.append(wrap)
    return card


# Opening light -----------------------------------------------------------------------------------

class LightSweep(Gtk.DrawingArea):
    """A band of pink and aqua light that sweeps down the window once when it opens."""

    BAND = 140

    def __init__(self):
        super().__init__(can_target=False)
        self.t = 1.0
        self.set_draw_func(self._draw)

    def run(self) -> None:
        if reduce_motion():
            return
        anim = Adw.TimedAnimation.new(self, 0, 1, 1100, Adw.CallbackAnimationTarget.new(self._set))
        anim.set_easing(Adw.Easing.EASE_IN_OUT_CUBIC)
        GLib.timeout_add(100, lambda: (anim.play(), False)[1])

    def _set(self, v: float) -> None:
        self.t = v
        self.queue_draw()

    def _draw(self, _a, cr, w, h):
        if self.t >= 1:
            return
        y = -self.BAND + (h + self.BAND) * ease(self.t)
        g = cairo.LinearGradient(0, y, 0, y + self.BAND)
        g.add_color_stop_rgba(0, *NEON_PINK, 0)
        g.add_color_stop_rgba(0.45, *NEON_PINK, 0.16)
        g.add_color_stop_rgba(0.6, *AQUA, 0.12)
        g.add_color_stop_rgba(1, *AQUA, 0)
        cr.set_operator(cairo.OPERATOR_ADD)
        cr.set_source(g)
        cr.rectangle(0, y, w, self.BAND)
        cr.fill()

