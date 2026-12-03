"""Stacked daily or monthly cost bars, coloured by provider, with a hover readout."""

from __future__ import annotations

from collections.abc import Callable

from gi.repository import Gtk

from .. import fmt


class UsageChart(Gtk.DrawingArea):
    def __init__(self, on_hover: Callable[[fmt.Bar | None], None]):
        super().__init__()
        self.set_content_height(72)
        self.set_hexpand(True)
        self.bars: list[fmt.Bar] = []
        self.hovered: int | None = None
        self.on_hover = on_hover
        self.set_draw_func(self._draw)
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", self._motion)
        motion.connect("leave", self._leave)
        self.add_controller(motion)

    def set_bars(self, bars: list[fmt.Bar]) -> None:
        self.bars = bars
        self.hovered = None
        self.queue_draw()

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
            alpha = 1 if self.hovered in (None, i) else 0.45
            if bar.cost == 0:
                cr.set_source_rgba(1, 1, 1, 0.10)
                cr.rectangle(x, height - 1.5, bar_w, 1.5)
                cr.fill()
                continue
            for p in fmt.PROVIDERS:
                h = bar.costs.get(p, 0) / top * (height - 2)
                if h <= 0:
                    continue
                cr.set_source_rgba(*fmt.COLORS[p], alpha)
                cr.rectangle(x, y - h, bar_w, h)
                cr.fill()
                y -= h
