"""Stacked daily or monthly cost bars, coloured by provider, with a hover readout. The bars grow
up from the baseline one after another whenever the period changes."""

from __future__ import annotations

from collections.abc import Callable

from gi.repository import Gtk

from .. import fmt
from .theme import reduce_motion

GROW_S = 0.55     # one bar's growth
STAGGER_S = 0.6   # spread of the start times across all bars


class UsageChart(Gtk.DrawingArea):
    def __init__(self, on_hover: Callable[[fmt.Bar | None], None]):
        super().__init__()
        self.set_content_height(72)
        self.set_hexpand(True)
        self.bars: list[fmt.Bar] = []
        self.hovered: int | None = None
        self._started: float | None = None
        self._tick = 0
        self.on_hover = on_hover
        self.set_draw_func(self._draw)
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", self._motion)
        motion.connect("leave", self._leave)
        self.add_controller(motion)

    def set_bars(self, bars: list[fmt.Bar], grow: bool = True) -> None:
        self.bars = bars
        self.hovered = None
        if grow and not reduce_motion():
            self._started = None
            if not self._tick:
                self._tick = self.add_tick_callback(self._frame)
        self.queue_draw()

    def _frame(self, _w, clock) -> bool:
        now = clock.get_frame_time() / 1e6
        if self._started is None:
            self._started = now
        self.queue_draw()
        if now - self._started > GROW_S + STAGGER_S:
            self._started, self._tick = None, 0
            return False
        return True

    def _grown(self, i: int) -> float:
        """0…1 for bar i, with a little overshoot like a spring."""
        if self._started is None:
            return 0.0 if self._tick else 1.0
        clock = self.get_frame_clock()
        now = clock.get_frame_time() / 1e6 if clock else self._started + 10
        delay = STAGGER_S * i / max(len(self.bars) - 1, 1)
        t = min(max((now - self._started - delay) / GROW_S, 0), 1)
        c = 1.4
        return 1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2  # ease-out-back

    def _slot(self, width: float) -> float:
        return width / max(len(self.bars), 1)

    def _motion(self, _ctl, x, _y):
        i = int(x // self._slot(self.get_width())) if self.bars else None
        i = i if i is not None and 0 <= i < len(self.bars) else None
        if i != self.hovered:
            self.hovered = i
            self.queue_draw()
            self.on_hover(self.bars[i] if i is not None else None)

    def _leave(self, _ctl):
        self.hovered = None
        self.queue_draw()
        self.on_hover(None)

    def _draw(self, _area, cr, width, height):
        if not self.bars:
            return
        top = max((b.cost for b in self.bars), default=0) or 1
        slot = self._slot(width)
        bar_w = max(1.0, slot * 0.7)
        for i, bar in enumerate(self.bars):
            x = i * slot + (slot - bar_w) / 2
            y = height
            grow = self._grown(i)
            alpha = 1 if self.hovered in (None, i) else 0.45
            if bar.cost == 0:
                cr.set_source_rgba(1, 1, 1, 0.10)
                cr.rectangle(x, height - 1.5, bar_w, 1.5)
                cr.fill()
                continue
            for p in fmt.PROVIDERS:
                h = bar.costs.get(p, 0) / top * (height - 2) * grow
                if h <= 0:
                    continue
                cr.set_source_rgba(*fmt.COLORS[p], alpha)
                cr.rectangle(x, y - h, bar_w, h)
                cr.fill()
                y -= h
