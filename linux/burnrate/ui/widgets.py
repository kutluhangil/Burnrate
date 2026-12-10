"""DotTiles pieces drawn with cairo: dot-matrix numerals, meters, tool logos, tiles, and the rise
the tiles make when the window opens."""

from __future__ import annotations

import math
from collections.abc import Callable
from pathlib import Path

from gi.repository import Adw, Gdk, GLib, Gtk, Pango

from .. import fmt
from .theme import OVER, TRACK, reduce_motion

LOGOS = Path(__file__).resolve().parents[1] / "assets" / "logos"

GLYPHS = {
    "0": ("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
    "1": ("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
    "2": ("01110", "10001", "00001", "00010", "00100", "01000", "11111"),
    "3": ("11110", "00001", "00001", "01110", "00001", "00001", "11110"),
    "4": ("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
    "5": ("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
    "6": ("00110", "01000", "10000", "11110", "10001", "10001", "01110"),
    "7": ("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
    "8": ("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
    "9": ("01110", "10001", "10001", "01111", "00001", "00010", "01100"),
    "$": ("00100", "01111", "10100", "01110", "00101", "11110", "00100"),
    "€": ("00111", "01000", "11110", "01000", "11110", "01000", "00111"),
    "₺": ("01000", "01010", "01100", "11000", "01001", "01001", "00110"),
    "%": ("11001", "11010", "00010", "00100", "01000", "01011", "10011"),
    "-": ("000", "000", "000", "111", "000", "000", "000"),
    "~": ("00000", "00000", "01000", "10101", "00010", "00000", "00000"),
    "+": ("000", "000", "010", "111", "010", "000", "000"),
    ".": ("0", "0", "0", "0", "0", "0", "1"),
    ",": ("00", "00", "00", "00", "00", "01", "10"),
    ":": ("0", "0", "1", "0", "0", "1", "0"),
    "h": ("10000", "10000", "10110", "11001", "10001", "10001", "10001"),
    "m": ("00000", "00000", "11010", "10101", "10101", "10101", "10101"),
    "s": ("00000", "00000", "01111", "10000", "01110", "00001", "11110"),
    "d": ("00001", "00001", "01101", "10011", "10001", "10011", "01101"),
    "K": ("10001", "10010", "10100", "11000", "10100", "10010", "10001"),
    "M": ("10001", "11011", "10101", "10101", "10001", "10001", "10001"),
    "B": ("11110", "10001", "10001", "11110", "10001", "10001", "11110"),
    " ": ("00", "00", "00", "00", "00", "00", "00"),
}


def glyph(c: str) -> tuple[str, ...]:
    return GLYPHS.get(c, GLYPHS[" "])


def dm_size(text: str, dot: float) -> tuple[float, float, float]:
    """Width, height and the gap between dots of `text` drawn with dots `dot` wide."""
    gap = max(1, round(dot * 0.35))
    cols = [len(glyph(c)[0]) for c in text]
    width = sum(n * dot + (n - 1) * gap for n in cols) + round(dot * 1.2) * max(0, len(cols) - 1)
    return width, 7 * dot + 6 * gap, gap


def fit_dot(text: str, dot: float, width: float) -> float:
    while width and dot > 2 and dm_size(text, dot)[0] > width:
        dot -= 0.5
    return dot


class DotMatrix(Gtk.DrawingArea):
    """Text in dots, at most `dot` big and shrunk to fit `width`; it can count up to its value."""

    def __init__(self, text: str, dot: float = 4, width: float = 0, over: bool = False):
        super().__init__(halign=Gtk.Align.START)
        self.dot = fit_dot(text, dot, width)
        self.over = over
        self._text = text
        self._resize()
        self.set_draw_func(self._draw)
        self.update_property([Gtk.AccessibleProperty.LABEL], [text])

    @property
    def text(self) -> str:
        return self._text

    def set_text(self, text: str) -> None:
        self._text = text
        self._resize()
        self.queue_draw()

    def count(self, start: float, end: float, render: Callable[[float], str]) -> None:
        """Counts from `start` to `end` over 0.6 s, as the macOS cost tile does."""
        if reduce_motion() or start == end:
            self.set_text(render(end))
            return
        target = Adw.CallbackAnimationTarget.new(lambda v: self.set_text(render(v)))
        anim = Adw.TimedAnimation.new(self, start, end, 600, target)
        anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
        anim.connect("done", lambda *_a: self.set_text(render(end)))
        anim.play()

    def _resize(self) -> None:
        w, h, _gap = dm_size(self._text, self.dot)
        self.set_content_width(math.ceil(w))
        self.set_content_height(math.ceil(h))

    def _draw(self, _area, cr, _w, _h) -> None:
        cr.set_source_rgb(*(OVER if self.over else (1, 1, 1)))
        dot = self.dot
        _width, _height, gap = dm_size(self._text, dot)
        x = 0.0
        for c in self._text:
            rows = glyph(c)
            for r, row in enumerate(rows):
                for col, on in enumerate(row):
                    if on == "1":
                        cr.arc(x + col * (dot + gap) + dot / 2, r * (dot + gap) + dot / 2, dot / 2, 0, 2 * math.pi)
                        cr.fill()
            n = len(rows[0])
            x += n * dot + (n - 1) * gap + round(dot * 1.2)


def rounded(cr, x, y, w, h, r) -> None:
    r = min(r, w / 2, h / 2)
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    cr.close_path()


class Bar(Gtk.DrawingArea):
    """A meter: a track and how much of it is used, grown in when `animate`."""

    def __init__(self, fraction: float, color, thick: bool = False, animate: bool = False):
        super().__init__(hexpand=True, valign=Gtk.Align.CENTER)
        self.fraction = max(0.0, min(1.0, fraction))
        self.color = color
        self._shown = 0.0 if animate and not reduce_motion() else self.fraction
        self.set_content_height(6 if thick else 4)
        self.set_draw_func(self._draw)
        if self._shown != self.fraction:
            self.connect("map", self._grow)

    def _grow(self, *_a) -> None:
        target = Adw.CallbackAnimationTarget.new(self._set)
        anim = Adw.TimedAnimation.new(self, 0, self.fraction, 700, target)
        anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
        anim.play()

    def _set(self, v: float) -> None:
        self._shown = v
        self.queue_draw()

    def _draw(self, _a, cr, w, h) -> None:
        rounded(cr, 0, 0, w, h, h / 2)
        cr.set_source_rgba(*TRACK)
        cr.fill()
        if self._shown > 0:
            rounded(cr, 0, 0, max(h, w * self._shown), h, h / 2)
            cr.set_source_rgb(*self.color)
            cr.fill()


def icon_name(*names: str) -> str:
    """The first of `names` the icon theme has; themes differ in which symbolic icons they ship."""
    display = Gdk.Display.get_default()
    theme = Gtk.IconTheme.get_for_display(display) if display else None
    return next((n for n in names if theme is not None and theme.has_icon(n)), names[-1])


def dot(color, size: int = 8) -> Gtk.DrawingArea:
    area = Gtk.DrawingArea(content_width=size, content_height=size, valign=Gtk.Align.CENTER)

    def draw(_a, cr, w, h):
        cr.arc(w / 2, h / 2, min(w, h) / 2, 0, 2 * math.pi)
        cr.set_source_rgba(*color) if len(color) == 4 else cr.set_source_rgb(*color)
        cr.fill()
    area.set_draw_func(draw)
    return area


def mark(pid: str, size: int = 14) -> Gtk.Widget:
    """A tool's logo, or its colour dot when it has none."""
    path = LOGOS / f"{pid}.png"
    if path.is_file():
        image = Gtk.Image.new_from_paintable(Gdk.Texture.new_from_filename(str(path)))
        image.set_pixel_size(size)
        image.set_valign(Gtk.Align.CENTER)
        return image
    return dot(fmt.COLORS.get(pid, (0.6, 0.6, 0.6)), max(6, size - 6))


def label(text: str = "", *classes: str, xalign: float = 0, **kw) -> Gtk.Label:
    return Gtk.Label(label=text, xalign=xalign, css_classes=list(classes), **kw)


def tile(*children: Gtk.Widget | None, click: Callable[[], None] | None = None, spacing: int = 6) -> Gtk.Box:
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=spacing, css_classes=["tile"])
    for child in children:
        if child is not None:
            box.append(child)
    if click:
        box.add_css_class("click")
        box.set_cursor(Gdk.Cursor.new_from_name("pointer"))
        gesture = Gtk.GestureClick()
        gesture.connect("released", lambda *_a: click())
        box.add_controller(gesture)
    return box


def tile_label(text: str, trail: str | None = None, icon: Gtk.Widget | None = None) -> Gtk.Box:
    row = Gtk.Box(spacing=6)
    if icon is not None:
        row.append(icon)
    row.append(label(text, "label", ellipsize=Pango.EllipsizeMode.END, hexpand=True))
    if trail:
        row.append(label(trail, "label"))
    return row


def line(*parts: Gtk.Widget | None, spacing: int = 8) -> Gtk.Box:
    row = Gtk.Box(spacing=spacing)
    for p in parts:
        if p is not None:
            row.append(p)
    return row


def rise(widgets: list[Gtk.Widget], step_ms: int = 45) -> None:
    """Brings the tiles in from a little below, one after another."""
    if reduce_motion():
        return
    for i, w in enumerate(widgets):
        w.set_opacity(0)

        def step(v, w=w):
            w.set_opacity(v)
            w.set_margin_top(round((1 - v) * 10))
        anim = Adw.TimedAnimation.new(w, 0, 1, 380, Adw.CallbackAnimationTarget.new(step))
        anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
        GLib.timeout_add(i * step_ms, lambda a=anim: a.play() and False)
