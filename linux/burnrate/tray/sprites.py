"""Tray character rendered from baked Lottie sprite strips (cairo)."""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path

import cairo

INK = (0.965, 0.961, 0.957)
ASSETS_DIR = Path(__file__).resolve().parent / "assets"


@dataclass(frozen=True)
class Clip:
    id: str
    frames: int
    fps: float
    width: int
    height: int
    surface: cairo.ImageSurface


_CACHE: tuple[dict, dict[str, Clip]] | None = None


def _load() -> tuple[dict, dict[str, Clip]]:
    global _CACHE
    if _CACHE is not None:
        return _CACHE
    manifest = json.loads((ASSETS_DIR / "manifest.json").read_text(encoding="utf-8"))
    clips: dict[str, Clip] = {}
    for cid, meta in manifest["clips"].items():
        surf = cairo.ImageSurface.create_from_png(str(ASSETS_DIR / f"{cid}.png"))
        clips[cid] = Clip(cid, int(meta["frames"]), float(meta["fps"]), int(meta["width"]), int(meta["height"]), surf)
    _CACHE = (manifest, clips)
    return _CACHE


def clip_info(working: bool, provider: str = "claude") -> Clip:
    manifest, clips = _load()
    cid = manifest["working"].get(provider, manifest["defaultWorking"]) if working else manifest["idle"]
    return clips.get(cid) or clips[manifest["defaultWorking"]]


def frame_index(phase: float, working: bool, provider: str = "claude") -> int:
    clip = clip_info(working, provider)
    wrapped = phase % 1.0
    return min(max(int(wrapped * clip.frames), 0), max(0, clip.frames - 1))


def render(kind: str, phase: float, working: bool, size: int, provider: str = "claude") -> cairo.ImageSurface:
    del kind
    clip = clip_info(working, provider)
    idx = frame_index(phase, working, provider)
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    cr = cairo.Context(surface)
    scale = min(size / clip.width, size / clip.height)
    dx = (size - clip.width * scale) / 2
    dy = (size - clip.height * scale) / 2
    cr.translate(dx, dy)
    cr.scale(scale, scale)
    cr.rectangle(0, 0, clip.width, clip.height)
    cr.clip()
    cr.set_source_surface(clip.surface, -idx * clip.width, 0)
    cr.get_source().set_filter(cairo.Filter.BEST)
    cr.paint()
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
            if a and a < 255:  # filtered scaling can leave a channel a step above alpha
                r, g, b = (min(255, c * 255 // a) for c in (r, g, b))
            out[o:o + 4] = bytes((a, r, g, b))
            o += 4
    return bytes(out)
