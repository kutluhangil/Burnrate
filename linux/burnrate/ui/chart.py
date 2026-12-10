"""Stacked daily or monthly cost columns coloured by tool, grown up from the baseline, with the
day's cost and tokens in a tooltip."""

from __future__ import annotations

from collections.abc import Callable

from gi.repository import Adw, Gtk

from .. import fmt
from .theme import reduce_motion
from .widgets import rounded


class UsageChart(Gtk.DrawingArea):
    def __init__(self, bars: list[fmt.Bar], providers: list[str], describe: Callable[[fmt.Bar], str],
                 height: int = 88, animate: bool = False):
        super().__init__(hexpand=True, has_tooltip=True)
        self.set_content_height(height)
        self.bars = bars
        self.providers = providers
        self.describe = describe
        self.hovered: int | None = None
        self._grown = 0.0 if animate and not reduce_motion() else 1.0
        self.set_draw_func(self._draw)
        self.connect("query-tooltip", self._tooltip)
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", lambda _c, x, _y: self._hover(self._index(x)))
        motion.connect("leave", lambda _c: self._hover(None))
        self.add_controller(motion)
        if self._grown < 1:
            self.connect("map", self._grow)

    def _grow(self, *_a) -> None:
        anim = Adw.TimedAnimation.new(self, 0, 1, 650, Adw.CallbackAnimationTarget.new(self._set))
        anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
        anim.play()

    def _set(self, v: float) -> None:
        self._grown = v
        self.queue_draw()

    def _index(self, x: float) -> int | None:
        if not self.bars:
            return None
        i = int(x // (self.get_width() / len(self.bars)))
        return i if 0 <= i < len(self.bars) else None

    def _hover(self, i: int | None) -> None:
        if i != self.hovered:
            self.hovered = i
            self.queue_draw()

    def _tooltip(self, _w, x, _y, _keyboard, tooltip) -> bool:
        i = self._index(x)
        if i is None:
            return False
        tooltip.set_text(self.describe(self.bars[i]))
        return True

    def _draw(self, _area, cr, width, height) -> None:
        if not self.bars:
            return
        totals = [sum(b.costs.get(p, 0) for p in self.providers) for b in self.bars]
        peak = max(totals, default=0) or 1
        slot = width / len(self.bars)
        bar_w = max(2.0, min(slot * 0.62, 14))
        for i, (bar, total) in enumerate(zip(self.bars, totals)):
            x = i * slot + (slot - bar_w) / 2
            if total <= 0:
                cr.set_source_rgba(1, 1, 1, 0.10)
                rounded(cr, x, height - 3, bar_w, 3, 1.5)
                cr.fill()
                continue
            alpha = 1 if self.hovered in (None, i) else 0.45
            col_h = max(3.0, total / peak * (height - 2) * self._grown)
            cr.save()
            rounded(cr, x, height - col_h, bar_w, col_h, min(bar_w / 2, 4))
            cr.clip()
            y = height
            for p in self.providers:
                h = bar.costs.get(p, 0) / total * col_h
                if h <= 0:
                    continue
                cr.set_source_rgba(*fmt.COLORS.get(p, (0.6, 0.6, 0.6)), alpha)
                cr.rectangle(x, y - h, bar_w, h)
                cr.fill()
                y -= h
            cr.restore()
