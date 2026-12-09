#!/usr/bin/env python3
"""Draws Burnrate's installer artwork in the DotTiles look, entirely from code.

Sand ground with soft colour blooms, black glass tiles, a dot arrow. Outputs:
  docs/design/installer-macos.png            1320x880  DMG background, 2x
  docs/design/installer-macos-1x.png         660x440   DMG background, 1x
  windows/build/wizard.bmp                   164x314   NSIS welcome/finish sidebar
  windows/build/header.bmp                   150x57    NSIS header (right aligned)
  docs/design/installer-windows-sidebar.png  656x1256  sidebar preview
  docs/design/installer-linux.png            1200x540  Linux welcome banner master
  linux/burnrate/assets/installer-linux.png  960x432   banner shipped in packages
  linux/burnrate/assets/icon-256.png         256x256   icon for the Linux welcome

The DMG tiles sit behind the icons Finder draws at dmg-settings.py's icon_locations; Finder
writes each name under its icon, so the tiles end just above the labels.

Run: uv run --with pillow python3 scripts/make-installer-art.py
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]

SAND = (0xEF, 0xE4, 0xD4)
INK = (0x1D, 0x18, 0x13)
INK2 = (0x5A, 0x4D, 0x40)
CAPTION = (0x4A, 0x40, 0x36)
TEAL = (0x1E, 0x8A, 0x9C)
PINK = (0xE8, 0x24, 0x94)
LIME = (0xC8, 0xC4, 0x34)
ORANGE = (0xEE, 0x84, 0x40)
GLASS = (10, 10, 12, 214)  # 0.84
SHADOW = (70, 35, 10)

FONT_FILES = ["/System/Library/Fonts/SFNS.ttf", "/System/Library/Fonts/Helvetica.ttc"]

Bloom = tuple[tuple[int, int, int], float, float, float, float]


def font(size: float) -> ImageFont.FreeTypeFont:
    for path in FONT_FILES:
        if Path(path).exists():
            return ImageFont.truetype(path, round(size))
    return ImageFont.load_default(round(size))


def bloom_mask(diameter: int) -> Image.Image:
    """A soft disc: full in the middle, fading smoothly to nothing at the edge."""
    ramp = Image.radial_gradient("L").resize((diameter, diameter), Image.Resampling.BICUBIC)

    def falloff(v: int) -> int:
        t = max(0.0, 1.0 - v / 255 * 1.42)  # radial_gradient reaches 255 at the corners
        return round(255 * t * t * (3 - 2 * t))

    return ramp.point(falloff)


def sand(size: tuple[int, int], blooms: list[Bloom]) -> Image.Image:
    """Sand ground; each bloom is (colour, centre x, centre y, diameter, opacity), lengths in widths."""
    w, _ = size
    img = Image.new("RGBA", size, (*SAND, 255))
    for color, cx, cy, d, alpha in blooms:
        diameter = max(2, round(d * w))
        mask = bloom_mask(diameter).point(lambda v, a=alpha: round(v * a))
        layer = Image.new("RGBA", (diameter, diameter), (*color, 255))
        layer.putalpha(mask)
        img.alpha_composite(layer, dest=(round(cx * w - diameter / 2), round(cy * w - diameter / 2)))
    return img


def glass_tile(img: Image.Image, box: tuple[float, float, float, float], radius: float, scale: float) -> None:
    """Black glass with a warm drop shadow and a hairline edge, as the panel's tiles."""
    x0, y0, x1, y1 = box
    shadow = Image.new("L", img.size, 0)
    inset, drop = 12 * scale, 16 * scale
    ImageDraw.Draw(shadow).rounded_rectangle(
        (x0 + inset, y0 + inset + drop, x1 - inset, y1 - inset + drop), radius=radius, fill=round(255 * 0.5)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(17 * scale))
    tint = Image.new("RGBA", img.size, (*SHADOW, 255))
    tint.putalpha(shadow)
    img.alpha_composite(tint)

    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle(box, radius=radius, fill=GLASS)
    d.rounded_rectangle(box, radius=radius, outline=(255, 255, 255, 36), width=max(1, round(0.5 * scale)))
    img.alpha_composite(layer)


def centered_text(img: Image.Image, text: str, cx: float, top: float, size: float, color: tuple[int, int, int]) -> None:
    d = ImageDraw.Draw(img)
    f = font(size)
    d.text((cx - d.textlength(text, font=f) / 2, top), text, font=f, fill=(*color, 255))


def dot_arrow(img: Image.Image, x: float, cy: float, scale: float) -> None:
    """Six dots and a dotted head, darkening towards the tip."""
    d = ImageDraw.Draw(img, "RGBA")
    r, step, pitch = 3.5 * scale, 14 * scale, 10 * scale
    dots = [(x + i * step, cy) for i in range(6)]
    head_x = x + 6 * step + 2 * scale
    for col, rows in enumerate([(-2, -1, 0, 1, 2), (-1, 0, 1), (0,)]):
        dots += [(head_x + col * pitch, cy + row * pitch) for row in rows]
    for i, (px, py) in enumerate(dots):
        alpha = round(255 * (0.22 + 0.6 * i / (len(dots) - 1)))
        d.ellipse((px - r, py - r, px + r, py + r), fill=(*INK, alpha))


def app_icon(size: int) -> Image.Image:
    icon = Image.open(ROOT / "linux" / "data" / "icons" / "512.png").convert("RGBA")
    return icon.resize((size, size), Image.Resampling.LANCZOS)


def build_macos() -> None:
    s = 2
    w, h = 660 * s, 440 * s
    img = sand((w, h), [
        (TEAL, 60 / 660, -10 / 660, 520 / 660, 0.5),
        (PINK, 350 / 660, 430 / 660, 460 / 660, 0.34),
        (LIME, 610 / 660, 40 / 660, 500 / 660, 0.5),
        (ORANGE, 590 / 660, 410 / 660, 460 / 660, 0.46),
    ])
    centered_text(img, "Burnrate", w / 2, 40 * s, 26 * s, INK)
    centered_text(img, "What your AI tools cost, from the menu bar", w / 2, 76 * s, 13 * s, INK2)
    # Icons are 112 pt, centred at (185, 222) and (475, 222); Finder's label starts near y 282.
    half = 60
    for cx in (185, 475):
        glass_tile(img, ((cx - half) * s, (222 - half) * s, (cx + half) * s, (222 + half) * s), 26 * s, s)
    dot_arrow(img, 262 * s, 222 * s, s)
    centered_text(img, "Drag Burnrate onto Applications", w / 2, 392 * s, 13 * s, CAPTION)

    out_2x = ROOT / "docs" / "design" / "installer-macos.png"
    out_1x = ROOT / "docs" / "design" / "installer-macos-1x.png"
    img.convert("RGB").save(out_2x, dpi=(144, 144), optimize=True)
    img.convert("RGB").resize((660, 440), Image.Resampling.LANCZOS).save(out_1x, dpi=(72, 72), optimize=True)
    print(f"macos: {out_2x.relative_to(ROOT)} + {out_1x.relative_to(ROOT)}")


def build_windows() -> None:
    s = 4
    w, h = 164 * s, 314 * s
    side = sand((w, h), [
        (TEAL, 0.05, 0.1, 1.5, 0.5),
        (LIME, 1.0, 0.55, 1.2, 0.44),
        (PINK, 0.1, 1.45, 1.3, 0.34),
        (ORANGE, 0.95, 1.8, 1.3, 0.46),
    ])
    tile = 96 * s
    x0, y0 = (w - tile) / 2, 84 * s
    glass_tile(side, (x0, y0, x0 + tile, y0 + tile), 22 * s, s)
    side.alpha_composite(app_icon(76 * s), dest=(round(x0 + 10 * s), round(y0 + 10 * s)))
    centered_text(side, "Burnrate", w / 2, 196 * s, 17 * s, INK)
    # Thin warm rule next to NSIS's white page.
    ImageDraw.Draw(side).line([(w - 2, 0), (w - 2, h)], fill=(214, 200, 182, 255), width=2)
    side.convert("RGB").save(ROOT / "docs" / "design" / "installer-windows-sidebar.png", optimize=True)
    side.convert("RGB").resize((164, 314), Image.Resampling.LANCZOS).save(ROOT / "windows" / "build" / "wizard.bmp")

    hs = 4
    hw, hh = 150 * hs, 57 * hs
    header = sand((hw, hh), [(TEAL, 0.15, 0.0, 0.7, 0.42), (ORANGE, 0.9, 0.4, 0.7, 0.42)])
    t = 46 * hs
    hx, hy = hw - t - 8 * hs, (hh - t) / 2
    glass_tile(header, (hx, hy, hx + t, hy + t), 11 * hs, hs / 2)
    header.alpha_composite(app_icon(36 * hs), dest=(round(hx + 5 * hs), round(hy + 5 * hs)))
    header.convert("RGB").resize((150, 57), Image.Resampling.LANCZOS).save(ROOT / "windows" / "build" / "header.bmp")
    print("windows: windows/build/wizard.bmp + windows/build/header.bmp")


def build_linux() -> None:
    w, h = 1200, 540
    banner = sand((w, h), [
        (TEAL, 0.1, -0.05, 0.55, 0.5),
        (PINK, 0.48, 0.52, 0.45, 0.32),
        (LIME, 0.9, 0.0, 0.5, 0.5),
        (ORANGE, 0.92, 0.45, 0.45, 0.46),
    ])
    banner.convert("RGB").save(ROOT / "docs" / "design" / "installer-linux.png", optimize=True)
    assets = ROOT / "linux" / "burnrate" / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    banner.convert("RGB").resize((960, 432), Image.Resampling.LANCZOS).save(assets / "installer-linux.png", optimize=True)
    Image.open(ROOT / "linux" / "data" / "icons" / "256.png").save(assets / "icon-256.png", optimize=True)
    print("linux: docs/design/installer-linux.png + linux/burnrate/assets/installer-linux.png")


def main() -> None:
    build_macos()
    build_windows()
    build_linux()


if __name__ == "__main__":
    main()
