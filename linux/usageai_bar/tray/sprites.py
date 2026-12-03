"""Tray characters drawn with cairo, port of UsageUI/MenuBarSprites.swift.

The Swift sprite's 18 x 18 point box is centred in a square icon, y up like AppKit.
`phase` runs 0..1 per walk cycle, `hop` 0..1 during the finished-turn jump.
"""

from __future__ import annotations

import math

import cairo

INK = (0.965, 0.961, 0.957)          # Adwaita light_1, for the dark top bar
KINDS = ("bit", "orbit", "bars", "none")

HEAD = (
    "......o.....",
    "......#.....",
    "...######...",
    "..#......#..",
    "..#.o..o.#..",
    "..#......#..",
    "...######...",
    "..#.====.#..",
    "..#......#..",
    "...######...",
)
LEGS_A = ("...#....#...", "..##....##..")
LEGS_B = ("....#..#....", "...##..##...")


def render(kind: str, phase: float, hop: float, working: bool, accent: tuple[float, float, float],
           size: int) -> cairo.ImageSurface:
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    cr = cairo.Context(surface)
    cr.scale(size / 22.0, size / 22.0)
    cr.translate(2, 20)
    cr.scale(1, -1)
    {"bit": _bit, "orbit": _orbit, "bars": _bars}.get(kind, _bit)(cr, phase, hop, working, accent)
    surface.flush()
    return surface


def argb_bytes(surface: cairo.ImageSurface) -> bytes:
    """Cairo's native premultiplied BGRA (little endian) -> straight ARGB in network order (SNI)."""
    w, h, stride = surface.get_width(), surface.get_height(), surface.get_stride()
    src = surface.get_data()
    out = bytearray(w * h * 4)
    o = 0
    for y in range(h):
        row = y * stride
        for x in range(w):
            b, g, r, a = src[row + 4 * x: row + 4 * x + 4]
            if a and a < 255:
                r, g, b = r * 255 // a, g * 255 // a, b * 255 // a
            out[o:o + 4] = bytes((a, r, g, b))
            o += 4
    return bytes(out)


def _bit(cr, phase, hop, working, accent):
    px = 1.4
    step = working and int(phase * 4) % 2 == 1
    bob = px if step else 0
    jump = math.sin(hop * math.pi) * 4
    ox, oy = 9 - px * 6, jump + bob * 0.5
    rows = HEAD + (LEGS_B if step else LEGS_A)
    blink_off = working and int(phase * 8) % 4 == 3
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == ".":
                continue
            y = oy + (len(rows) - 1 - r) * px - (bob * 0.5 if r >= len(HEAD) else 0)
            if ch == "o":
                alpha = 0.25 if (r == 0 and blink_off) else 1
                cr.set_source_rgba(*accent, alpha)
            elif ch == "=":
                cr.set_source_rgba(*(accent if working else INK), 1 if working else 0.45)
            else:
                cr.set_source_rgb(*INK)
            cr.rectangle(ox + c * px, y, px, px)
            cr.fill()


def _orbit(cr, phase, hop, working, accent):
    cx, cy = 9, 9 + math.sin(hop * math.pi) * 3
    cr.set_line_width(1)
    cr.set_source_rgba(*INK, 0.35)
    cr.arc(cx, cy, 7, 0, 2 * math.pi)
    cr.stroke()
    cr.set_source_rgb(*INK)
    cr.arc(cx, cy, 3, 0, 2 * math.pi)
    cr.fill()
    angle = (phase if working else 0.125) * 2 * math.pi
    cr.set_source_rgb(*accent)
    cr.arc(cx + 7 * math.cos(angle), cy + 7 * math.sin(angle), 2.2, 0, 2 * math.pi)
    cr.fill()


def _bars(cr, phase, hop, working, accent):
    lift = math.sin(hop * math.pi) * 3
    rest = (0.45, 0.7, 0.55, 0.35)
    cr.set_source_rgb(*(accent if working else INK))
    for i in range(4):
        t = (phase + i * 0.23) * 2 * math.pi
        level = 0.35 + 0.65 * abs(math.sin(t)) if working else rest[i]
        x, y, w, h, r = 1.5 + i * 4, 2 + lift, 3, level * 13, 1.2
        cr.new_sub_path()
        cr.arc(x + w - r, y + r, r, -math.pi / 2, 0)
        cr.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        cr.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
        cr.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
        cr.close_path()
        cr.fill()
