"""Tray characters drawn with cairo, port of UsageUI/MenuBarSprites.swift.

The Swift sprite's 18 x 18 point box is centred in a square icon, y up like AppKit.
`phase` runs 0..1 per walk cycle, `hop` 0..1 during the finished-turn jump.
"""

from __future__ import annotations

import math

import cairo

from ..config import CHARACTERS as KINDS, resolve_kind

INK = (0.965, 0.961, 0.957)          # Adwaita light_1, for the dark top bar
WHITE = (1.0, 1.0, 1.0)
BLACK = (0.0, 0.0, 0.0)
UNICODE_FRAMES = (0, 1, 2, 3, 4, 5, 4, 3, 2, 1)


def _mix(col: tuple[float, float, float], target: tuple[float, float, float], frac: float) -> tuple[float, float, float]:
    t = min(max(frac, 0.0), 1.0)
    return (
        col[0] + (target[0] - col[0]) * t,
        col[1] + (target[1] - col[1]) * t,
        col[2] + (target[2] - col[2]) * t,
    )


def _disc(cr, cx, cy, r, col, alpha=1.0):
    cr.set_source_rgba(*col, alpha)
    cr.arc(cx, cy, r, 0, 2 * math.pi)
    cr.fill()


def _ring(cr, cx, cy, rx, ry, width, col, alpha=1.0):
    cr.save()
    cr.translate(cx, cy)
    cr.scale(rx, ry)
    cr.arc(0, 0, 1.0, 0, 2 * math.pi)
    cr.restore()
    cr.set_line_width(width)
    cr.set_source_rgba(*col, alpha)
    cr.stroke()


def _triangle(cr, a, b, c, col, alpha=1.0):
    cr.set_source_rgba(*col, alpha)
    cr.move_to(*a)
    cr.line_to(*b)
    cr.line_to(*c)
    cr.close_path()
    cr.fill()


def _tapered_ray(cr, cx, cy, angle, length, half_w, col, alpha=1.0):
    ux, uy = math.cos(angle), math.sin(angle)
    nx, ny = -uy, ux
    sh = length * 0.28
    cr.set_source_rgba(*col, alpha)
    cr.move_to(cx, cy)
    cr.line_to(cx + ux * sh + nx * half_w, cy + uy * sh + ny * half_w)
    cr.line_to(cx + ux * length, cy + uy * length)
    cr.line_to(cx + ux * sh - nx * half_w, cy + uy * sh - ny * half_w)
    cr.close_path()
    cr.fill()


def _curved_star4(cr, cx, cy, radius, pinch, angle, col, alpha=1.0):
    ctrl = radius * pinch
    cr.set_source_rgba(*col, alpha)
    for i in range(4):
        a0 = angle + i * (math.pi / 2)
        a_mid = a0 + math.pi / 4
        a1 = a0 + math.pi / 2
        x0, y0 = cx + radius * math.cos(a0), cy + radius * math.sin(a0)
        x1, y1 = cx + radius * math.cos(a1), cy + radius * math.sin(a1)
        qx, qy = cx + ctrl * math.cos(a_mid), cy + ctrl * math.sin(a_mid)
        cp1x, cp1y = x0 + (qx - x0) * (2.0 / 3.0), y0 + (qy - y0) * (2.0 / 3.0)
        cp2x, cp2y = x1 + (qx - x1) * (2.0 / 3.0), y1 + (qy - y1) * (2.0 / 3.0)
        if i == 0:
            cr.move_to(x0, y0)
        cr.curve_to(cp1x, cp1y, cp2x, cp2y, x1, y1)
    cr.close_path()
    cr.fill()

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
    cx, cy = 9.0, 9.0 + math.sin(hop * math.pi) * 2.4
    idx = min(max(int(phase * len(UNICODE_FRAMES)), 0), len(UNICODE_FRAMES) - 1)
    step = 5 if hop > 0.1 else (UNICODE_FRAMES[idx] if working else 3)
    rot = -phase * (math.pi / 3) if working else 0.0

    if step == 0:
        _ring(cr, cx, cy, 3.8, 3.8, 0.7, col, 0.30)
        _disc(cr, cx, cy, 2.0, col)
        return

    specs = (
        (0, 0.0, 0.0, 0.0, 0.0, 0.0),
        (8, 5.6, 2.7, 1.05, 0.55, 0.0),
        (6, 6.6, 5.4, 0.95, 0.78, 0.0),
        (8, 7.4, 5.0, 0.95, 0.70, 0.0),
        (10, 7.7, 6.0, 0.86, 0.68, 1.0),
        (12, 8.0, 6.4, 0.80, 0.64, 1.1),
    )
    count, length, alt_len, hw, alt_hw, gleam = specs[step]
    for i in range(count):
        angle = rot + i * (2 * math.pi / count)
        even = i % 2 == 0
        alpha = 0.62 if (step == 1 and not even) else 1.0
        _tapered_ray(cr, cx, cy, angle, length if even else alt_len, hw if even else alt_hw, col, alpha)
    if gleam > 0:
        gleam_alpha = (0.42 if step == 5 else 0.35) if working else 0.18
        _disc(cr, cx, cy, gleam, WHITE, gleam_alpha)


def _helix(cr, phase, hop, working, accent):
    col = accent if working else INK
    cx, cy = 9.0, 9.0 + math.sin(hop * math.pi) * 2.2
    base = (phase if working else 0.4) * 2 * math.pi
    tilt, amp = 0.38, 4.6

    def proj(x, u):
        return (cx + x * math.cos(tilt) - u * math.sin(tilt), cy + x * math.sin(tilt) + u * math.cos(tilt))

    strand_a, strand_b = [], []
    for s in range(21):
        frac = s / 20.0
        theta = base + frac * 5.0 * 0.78
        x, u = amp * math.cos(theta), -5.8 + frac * 11.6
        strand_a.append(proj(x, u))
        strand_b.append(proj(-x, u))

    beads = []
    cr.set_line_width(0.95)
    cr.set_line_cap(cairo.LINE_CAP_ROUND)
    for level in range(5):
        frac = level / 4.0
        theta = base + frac * 5.0 * 0.78
        x, z, u = amp * math.cos(theta), math.sin(theta), -5.8 + frac * 11.6
        pa, pb = proj(x, u), proj(-x, u)
        beads.extend(((pa[0], pa[1], z), (pb[0], pb[1], -z)))
        rung_alpha = min(0.45, abs(z) * 0.55)
        if rung_alpha > 0.08:
            cr.set_source_rgba(*INK, rung_alpha)
            cr.move_to(*pa)
            cr.line_to(*pb)
            cr.stroke()

    cr.set_line_join(cairo.LINE_JOIN_ROUND)
    for pts in (strand_a, strand_b):
        cr.set_source_rgba(*col, 0.35)
        for i, pt in enumerate(pts):
            cr.move_to(*pt) if i == 0 else cr.line_to(*pt)
        cr.stroke()

    for bx, by, depth in sorted(beads, key=lambda item: item[2]):
        r = 1.05 + 0.45 * (depth + 1) if depth < 0 else 1.50 + 0.50 * depth
        a = 0.28 + 0.30 * (depth + 1) if depth < 0 else 1.0
        _disc(cr, bx, by, r, col, a)
        if depth > 0.35:
            _disc(cr, bx - 0.35, by + 0.35, 0.45, WHITE, 0.55)


def _levitate(cr, phase, hop, working, accent):
    col = accent if working else INK
    float_y = math.sin(phase * 2 * math.pi) * 1.4 if working else 0.0
    jump = math.sin(hop * math.pi) * 2.4

    base_rx = 5.4 - float_y * 0.45
    _ring(cr, 9.0, 2.6, base_rx, 1.3, 0.95, col, (0.50 - float_y * 0.08) if working else 0.35)
    if working:
        _ring(cr, 9.0, 2.6, 2.6 + phase * 5.2, 0.65 + phase * 1.15, 0.75, accent, (1.0 - phase) * 0.42)

    cy = 11.0 + float_y + jump
    top = (9.0, cy + 5.2)
    bottom = (9.0, cy - 3.9)
    spin = (phase if working else 0.17) * 2 * math.pi
    corners = []
    for i in range(4):
        a = spin + i * (math.pi / 2)
        corners.append(((9.0 + 4.8 * math.sin(a), cy + 0.2 - 0.85 * math.cos(a)), a))

    for i in range(4):
        pa, ang = corners[i]
        pb, _ = corners[(i + 1) % 4]
        mid_a = ang + math.pi / 4
        if math.cos(mid_a) < -0.05:
            continue
        light = -math.sin(mid_a)
        upper = _mix(col, WHITE, 0.08 + 0.26 * light) if light >= 0 else _mix(col, BLACK, 0.10 - 0.22 * light)
        lower = _mix(col, BLACK, 0.22 - 0.08 * light) if light >= 0 else _mix(col, BLACK, 0.32 - 0.20 * light)
        _triangle(cr, top, pa, pb, upper)
        _triangle(cr, pa, bottom, pb, lower)
        if math.cos(mid_a) > 0.55:
            cr.set_line_width(0.55)
            cr.set_source_rgba(*WHITE, 0.45)
            cr.move_to(*top)
            cr.line_to(*pa)
            cr.stroke()


def _spark(cr, phase, hop, working, accent):
    col = accent if working else INK
    cx, cy = 9.0, 9.0 + math.sin(hop * math.pi) * 2.2
    pulse = 0.80 + 0.20 * math.sin(phase * 2 * math.pi) if working else 0.88
    tilt = math.sin(phase * 2 * math.pi) * 0.14 if working else 0.0
    _curved_star4(cr, cx, cy, 7.6 * pulse, 0.16, tilt, col)
    _curved_star4(cr, cx, cy, 3.2 * pulse, 0.18, tilt, WHITE, 0.42 if working else 0.20)
    if working:
        s1 = max(0.0, math.sin(phase * 2 * math.pi)) ** 1.4
        s2 = max(0.0, math.sin((phase + 0.5) * 2 * math.pi)) ** 1.4
        _curved_star4(cr, cx + 5.1, cy + 4.9, 0.6 + 2.1 * s1, 0.20, 0.0, accent, 0.35 + 0.65 * s1)
        _curved_star4(cr, cx - 5.2, cy - 4.7, 0.5 + 1.8 * s2, 0.20, 0.0, accent, 0.30 + 0.70 * s2)


def _orbit(cr, phase, hop, working, accent):
    col = accent if working else INK
    cx, cy = 9.0, 9.0 + math.sin(hop * math.pi) * 2.2
    _ring(cr, cx, cy, 6.8, 6.8, 0.9, INK, 0.30)
    _disc(cr, cx, cy, 2.7, INK)
    _disc(cr, cx - 0.6, cy + 0.6, 0.85, WHITE, 0.35)
    angle = (phase if working else 0.125) * 2 * math.pi
    if working:
        for step in range(1, 7):
            frac = step / 6.0
            tail_a = angle - frac * (72.0 * math.pi / 180.0)
            _disc(cr, cx + 6.8 * math.cos(tail_a), cy + 6.8 * math.sin(tail_a), 1.5 - frac * 1.05, col, 0.55 - frac * 0.47)
    mx, my = cx + 6.8 * math.cos(angle), cy + 6.8 * math.sin(angle)
    _disc(cr, mx, my, 2.1, col)
    _disc(cr, mx - 0.45, my + 0.45, 0.6, WHITE, 0.45)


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
