#!/usr/bin/env python3
"""Prepares OS-native installer artwork from Gemini-generated gouache master images.

Inputs (docs/design/raw/):
  installer-macos-raw.jpg    3:2 landscape pastel paper + perimeter critters
  installer-windows-raw.jpg  9:16 vertical pastel paper + peeking critters + 4-blob totem
  installer-linux-raw.jpg    16:9 wide pastel paper + perimeter critters

Outputs:
  docs/design/installer-macos.png            1320x880  (macOS DMG 2x Retina, with drag arrow)
  docs/design/installer-macos-1x.png         660x440   (macOS DMG 1x for multi-res TIFF)
  docs/design/installer-windows-sidebar.png  656x1256  (hi-res preview of Windows sidebar)
  windows/build/wizard.bmp                   164x314   (24-bit BMP for MUI_WELCOMEFINISHPAGE_BITMAP)
  windows/build/header.bmp                   150x57    (24-bit BMP for MUI_HEADERIMAGE_BITMAP)
  docs/design/installer-linux.png            1200x540  (Linux Adwaita welcome banner master)
  linux/usageai_bar/assets/installer-linux.png  960x432 (bundled inside .deb & PKGBUILD)
  linux/usageai_bar/assets/icon-256.png         256x256 (bundled app icon for Welcome overlay)

Run via: uv run --with pillow python3 scripts/make-installer-art.py
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "docs" / "design" / "raw"


def draw_curved_arrow(
    canvas: Image.Image,
    p0: tuple[float, float],
    ctrl: tuple[float, float],
    p2: tuple[float, float],
    color: tuple[int, int, int] = (124, 108, 224),
    width: float = 3.6,
) -> None:
    """Draws the delicate curved drag-to-Applications arrow between macOS DMG icons."""
    overlay = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    steps = 140
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt * mt * p0[0] + 2 * mt * t * ctrl[0] + t * t * p2[0]
        y = mt * mt * p0[1] + 2 * mt * t * ctrl[1] + t * t * p2[1]
        pts.append((x, y))

    # Small dot at start of arc
    r_dot = width * 1.45
    d.ellipse((p0[0] - r_dot, p0[1] - r_dot, p0[0] + r_dot, p0[1] + r_dot), fill=(*color, 235))

    # Smooth anti-aliased curved shaft
    r_line = width * 0.5
    for i in range(len(pts) - 1):
        d.line([pts[i], pts[i + 1]], fill=(*color, 225), width=max(1, int(round(width))))
        d.ellipse((pts[i][0] - r_line, pts[i][1] - r_line, pts[i][0] + r_line, pts[i][1] + r_line), fill=(*color, 225))

    # Delicate filled arrowhead aligned with curve end tangent
    tx, ty = p2[0] - ctrl[0], p2[1] - ctrl[1]
    tlen = math.hypot(tx, ty) or 1.0
    ux, uy = tx / tlen, ty / tlen
    px, py = -uy, ux
    head_len = width * 4.5
    head_w = width * 3.1
    tip = (p2[0] + ux * 2.0, p2[1] + uy * 2.0)
    left = (p2[0] - ux * head_len + px * head_w, p2[1] - uy * head_len + py * head_w)
    right = (p2[0] - ux * head_len - px * head_w, p2[1] - uy * head_len - py * head_w)
    notch = (p2[0] - ux * head_len * 0.72, p2[1] - uy * head_len * 0.72)
    d.polygon([tip, left, notch, right], fill=(*color, 240))

    canvas.alpha_composite(overlay)


def paste_icon_badge(canvas: Image.Image, center: tuple[int, int], size: int) -> None:
    icon = Image.open(ROOT / "linux" / "data" / "icons" / "512.png").convert("RGBA")
    icon = icon.resize((size, size), Image.Resampling.LANCZOS)

    alpha = icon.getchannel("A")
    pad = size // 3
    sw, sh = size + pad * 2, size + pad * 2
    shadow = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    sh_alpha = Image.new("L", (sw, sh), 0)
    sh_alpha.paste(alpha, (pad, pad + int(size * 0.08)))
    sh_alpha = sh_alpha.filter(ImageFilter.GaussianBlur(radius=size * 0.11))
    sh_alpha = sh_alpha.point(lambda p: int(p * 0.28))
    shadow.paste((28, 20, 40, 255), (0, 0, sw, sh), sh_alpha)

    cx, cy = center
    canvas.alpha_composite(shadow, dest=(cx - sw // 2, cy - sh // 2))
    canvas.alpha_composite(icon, dest=(cx - size // 2, cy - size // 2))


def build_macos() -> None:
    src = Image.open(RAW / "installer-macos-raw.jpg").convert("RGBA")
    bg = ImageOps.fit(src, (1320, 880), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))

    # Finder places UsageAI Bar.app @ (185, 222) pt -> (370, 444) 2x
    # and Applications @ (475, 222) pt -> (950, 444) 2x
    draw_curved_arrow(
        bg,
        p0=(508, 396),
        ctrl=(660, 344),
        p2=(812, 396),
        color=(124, 108, 224),
        width=3.6,
    )

    out_2x = ROOT / "docs" / "design" / "installer-macos.png"
    out_1x = ROOT / "docs" / "design" / "installer-macos-1x.png"
    bg.convert("RGB").save(out_2x, dpi=(144, 144), optimize=True)
    bg.convert("RGB").resize((660, 440), Image.Resampling.LANCZOS).save(out_1x, dpi=(72, 72), optimize=True)
    print(f"macos: {out_2x} (1320x880) + {out_1x} (660x440)")


def build_windows() -> None:
    src = Image.open(RAW / "installer-windows-raw.jpg").convert("RGBA")
    # 164:314 = 0.5223 ratio (slightly wider than 9:16=0.5625, fit cleanly keeping all left critters + totem)
    sidebar = ImageOps.fit(src, (656, 1256), method=Image.Resampling.LANCZOS, centering=(0.25, 0.52))
    # Subtle 1px warm paper right edge divider next to white NSIS panel
    d = ImageDraw.Draw(sidebar)
    d.line([(654, 0), (654, 1256)], fill=(224, 218, 232, 255), width=2)

    preview = ROOT / "docs" / "design" / "installer-windows-sidebar.png"
    sidebar.convert("RGB").save(preview, optimize=True)

    bmp_sidebar = ROOT / "windows" / "build" / "wizard.bmp"
    sidebar.convert("RGB").resize((164, 314), Image.Resampling.LANCZOS).save(bmp_sidebar, format="BMP")

    # Header banner (150x57 BMP) crafted from top of Gemini macOS/Linux paper artwork + Token Totem icon
    src_wide = Image.open(RAW / "installer-linux-raw.jpg").convert("RGBA")
    header = ImageOps.fit(src_wide, (600, 228), method=Image.Resampling.LANCZOS, centering=(0.5, 0.15))
    paste_icon_badge(header, center=(300, 114), size=144)

    header_preview = ROOT / "docs" / "design" / "installer-windows-header.png"
    header.convert("RGB").save(header_preview, optimize=True)
    header_bmp = ROOT / "windows" / "build" / "header.bmp"
    header.convert("RGB").resize((150, 57), Image.Resampling.LANCZOS).save(header_bmp, format="BMP")
    print(f"windows: {bmp_sidebar} (164x314 BMP) + {header_bmp} (150x57 BMP)")


def build_linux() -> None:
    src = Image.open(RAW / "installer-linux-raw.jpg").convert("RGBA")
    banner = ImageOps.fit(src, (1200, 540), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))

    out_doc = ROOT / "docs" / "design" / "installer-linux.png"
    banner.convert("RGB").save(out_doc, optimize=True)

    assets = ROOT / "linux" / "usageai_bar" / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    out_app = assets / "installer-linux.png"
    banner.convert("RGB").resize((960, 432), Image.Resampling.LANCZOS).save(out_app, optimize=True)

    icon_dst = assets / "icon-256.png"
    Image.open(ROOT / "linux" / "data" / "icons" / "256.png").save(icon_dst, optimize=True)
    print(f"linux: {out_doc} (1200x540) + {out_app} (960x432) + {icon_dst}")


def main() -> None:
    build_macos()
    build_windows()
    build_linux()


if __name__ == "__main__":
    main()
