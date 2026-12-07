"""Tray characters drawn with cairo, port of UsageUI/MenuBarSprites.swift.

The Swift sprite's 18 x 18 point box is centred in a square icon, y up like AppKit.
`phase` runs 0..1 per walk cycle, `hop` 0..1 during the finished-turn jump.
"""

from __future__ import annotations

import math

import cairo

from ..config import CHARACTERS as KINDS, resolve_kind

INK = (0.965, 0.961, 0.957)          # Adwaita light_1, for the dark top bar
UNICODE_FRAMES = (0, 1, 2, 3, 4, 5, 4, 3, 2, 1)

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
           size: int, provider: str = "claude") -> cairo.ImageSurface:
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    cr = cairo.Context(surface)
    cr.scale(size / 22.0, size / 22.0)
    cr.translate(2, 20)
    cr.scale(1, -1)
    resolved = resolve_kind(kind, provider)
    drawers = {
        "bit": _bit,
        "unicode": _unicode,
        "helix": _helix,
        "levitate": _levitate,
        "spark": _spark,
        "orbit": _orbit,
        "bars": _bars,
    }
    drawers.get(resolved, _bit)(cr, phase, hop, working, accent)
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
    blink_off = working and int(phase * 4) == 3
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


def _unicode(cr, phase, hop, working, accent):
    col = accent if working else INK
    cx, cy = 9, 9 + math.sin(hop * math.pi) * 3
    idx = min(max(int(phase * len(UNICODE_FRAMES)), 0), len(UNICODE_FRAMES) - 1)
    step = 5 if hop > 0.1 else (UNICODE_FRAMES[idx] if working else 3)
    rot = phase * (math.pi / 3) if working else 0.0

    if step == 0:
        cr.set_source_rgb(*col)
        cr.arc(cx, cy, 1.8, 0, 2 * math.pi)
        cr.fill()
        return

    specs = (
        (0, 0.0, 0.0, 0.0, 1.8),
        (4, 4.6, 4.6, 1.5, 0.0),
        (6, 6.0, 6.0, 1.35, 0.0),
        (8, 6.8, 4.8, 1.3, 0.0),
        (8, 7.2, 7.2, 1.65, 1.8),
        (12, 7.6, 6.0, 1.3, 2.0),
    )
    count, length, alt_len, width, core = specs[step]
    cr.set_source_rgb(*col)
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    cr.set_line_width(width)
    for i in range(count):
        angle = rot + i * (2 * math.pi / count)
        radius = length if i % 2 == 0 else alt_len
        cr.move_to(cx, cy)
        cr.line_to(cx + radius * math.cos(angle), cy + radius * math.sin(angle))
        cr.stroke()
    if core > 0:
        cr.arc(cx, cy, core, 0, 2 * math.pi)
        cr.fill()


def _helix(cr, phase, hop, working, accent):
    cx, cy = 9, 9 + math.sin(hop * math.pi) * 3
    spin = phase * 2 * math.pi if working else 0.0
    rx, ry = 7.0, 3.3
    cr.set_line_width(1.15)
    for tilt in (math.pi / 6, -math.pi / 6):
        a = tilt + spin * 0.25
        cr.new_sub_path()
        for s in range(33):
            t = s / 32.0 * 2 * math.pi
            px, py = rx * math.cos(t), ry * math.sin(t)
            x = cx + px * math.cos(a) - py * math.sin(a)
            y = cy + px * math.sin(a) + py * math.cos(a)
            cr.move_to(x, y) if s == 0 else cr.line_to(x, y)
        cr.close_path()
        cr.set_source_rgba(*INK, 0.45 if working else 0.75)
        cr.stroke()

    cr.set_source_rgb(*INK)
    cr.arc(cx, cy, 1.7, 0, 2 * math.pi)
    cr.fill()

    cr.set_source_rgb(*(accent if working else INK))
    for idx, tilt in enumerate((math.pi / 6, -math.pi / 6)):
        t = (phase if working else 0.125) * 2 * math.pi + (math.pi if idx == 1 else 0.0)
        a = tilt + spin * 0.25
        px, py = rx * math.cos(t), ry * math.sin(t)
        cr.arc(cx + px * math.cos(a) - py * math.sin(a), cy + px * math.sin(a) + py * math.cos(a), 2.0, 0, 2 * math.pi)
        cr.fill()


def _levitate(cr, phase, hop, working, accent):
    jump = math.sin(hop * math.pi) * 3
    float_y = math.sin(phase * 2 * math.pi) * 1.8 if working else 0.0

    cr.save()
    cr.translate(9.0, 3.4)
    cr.scale(6.0, 1.6)
    cr.arc(0, 0, 1.0, 0, 2 * math.pi)
    cr.restore()
    cr.set_line_width(1.2)
    cr.set_source_rgba(*INK, 0.45)
    cr.stroke()

    cy = 10.4 + float_y + jump
    cr.set_source_rgb(*(accent if working else INK))
    cr.move_to(9.0, cy + 5.6)
    cr.line_to(13.8, cy - 0.8)
    cr.line_to(9.0, cy - 3.6)
    cr.line_to(4.2, cy - 0.8)
    cr.close_path()
    cr.fill()

    if working:
        for dx, offset in ((-5.8, 0.0), (5.8, 0.5)):
            p = (phase + offset) % 1.0
            py = 3.2 + p * 11.5
            cr.set_source_rgba(*accent, (1.0 - p) * 0.9)
            cr.arc(9.0 + dx, py, 1.1, 0, 2 * math.pi)
            cr.fill()


def _draw_star4(cr, cx, cy, radius, inner, angle):
    for i in range(8):
        rad = angle + i * (math.pi / 4)
        length = radius if i % 2 == 0 else inner
        x, y = cx + length * math.cos(rad), cy + length * math.sin(rad)
        cr.move_to(x, y) if i == 0 else cr.line_to(x, y)
    cr.close_path()
    cr.fill()


def _spark(cr, phase, hop, working, accent):
    cx, cy = 9, 9 + math.sin(hop * math.pi) * 3
    pulse = 0.72 + 0.28 * abs(math.sin(phase * math.pi)) if working else 0.85
    tilt = math.sin(phase * 2 * math.pi) * 0.22 if working else 0.0
    cr.set_source_rgb(*(accent if working else INK))
    _draw_star4(cr, cx, cy, 7.4 * pulse, 2.1 * pulse, tilt)
    if working:
        a1 = 0.25 + 0.75 * abs(math.sin(phase * 2 * math.pi))
        a2 = 0.25 + 0.75 * abs(math.cos(phase * 2 * math.pi))
        cr.set_source_rgba(*accent, a1)
        _draw_star4(cr, cx + 5.2, cy + 5.2, 2.3, 0.7, 0.0)
        cr.set_source_rgba(*accent, a2)
        _draw_star4(cr, cx - 5.2, cy - 5.2, 2.0, 0.6, 0.0)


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
