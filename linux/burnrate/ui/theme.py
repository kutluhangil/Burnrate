"""The macOS panel's Vice City dusk (GTA VI cover tones): a plum sunset sinking into night blue,
glowing cards that each have their own gradient, neon pink highlights and pool-aqua "live"."""

from __future__ import annotations

import cairo
from gi.repository import Adw, GLib, Gtk

NEON_PINK = (1.0, 0.176, 0.584)    # #FF2D95
SUNSET = (1.0, 0.478, 0.184)       # #FF7A2F
AQUA = (0.361, 0.882, 0.902)       # #5CE1E6
LILAC = (0.765, 0.651, 1.0)        # #C3A6FF
YELLOW = (1.0, 0.914, 0.541)       # #FFE98A
MINT = (0.486, 0.961, 0.824)       # #7CF5D2
OVER = (1.0, 0.302, 0.427)         # #FF4D6D

# Each card style: its colour lit from the upper left (core, middle, edge), as in glow-widgets, and
# the colour of its icons.
STYLES = {
    "sunset": (("#e8417e", "#8e2457", "#2a1035"), "#ffe98a"),
    "ocean": (("#0f8fa3", "#0f4f73", "#0b1633"), "#5ce1e6"),
    "dusk": (("#7a45c4", "#3f2380", "#150f35"), "#c3a6ff"),
    "night": (("#2f45a8", "#1a2463", "#0b1030"), "#5ce1e6"),
    "coral": (("#e0603e", "#8a2e3e", "#24112e"), "#ff7a2f"),
    "mint": (("#14a08c", "#0f5a5e", "#0a1f2c"), "#7cf5d2"),
}


def _card_css() -> str:
    rules = []
    for name, ((top, mid, bottom), glow) in STYLES.items():
        rules.append(
            f".glow.{name} {{ background-color: {bottom}; background-image: radial-gradient(circle farthest-corner "
            f"at 20% 0%, {top}, {mid} 45%, {bottom}); }}\n"
            f".glow.{name} .tile-title image, .glow.{name} .stat-label image {{ color: {glow}; }}")
    return "\n".join(rules)


CSS = """
@define-color accent_bg_color #ff2d95;
@define-color accent_fg_color #ffffff;
@define-color accent_color #ff7ab8;
window.vice {
  background-color: #0b0d22;
  background-image: linear-gradient(180deg, #2b1436 0%, #181331 42%, #0b0d22 100%);
  color: #faf8ff;
}
window.vice headerbar { background: transparent; box-shadow: none; }
.glow {
  padding: 12px;
  border-radius: 16px;
  box-shadow: 0 14px 30px -14px rgba(0,0,0,0.6), inset 0 1px rgba(255,255,255,0.14),
    inset 0 0 0 1px rgba(255,255,255,0.05);
  transition: box-shadow 400ms ease, transform 500ms cubic-bezier(0.2, 0.8, 0.2, 1);
}
.glow:hover {
  transform: scale(1.012);
  box-shadow: 0 16px 34px -14px rgba(0,0,0,0.65), inset 0 1px rgba(255,255,255,0.20),
    inset 0 0 0 1px rgba(255,255,255,0.08);
}
.tile-title { font-size: 0.85em; font-weight: 700; color: rgba(255,255,255,0.66); }
.chip {
  padding: 2px 8px;
  border-radius: 999px;
  background-color: rgba(255,255,255,0.12);
  font-size: 0.82em;
  font-weight: 600;
}
.chip.live { color: #5ce1e6; background-color: rgba(92,225,230,0.16); }
.period-picker { padding: 3px; border-radius: 999px; background-color: rgba(255,255,255,0.06); }
.period-picker > button {
  border-radius: 999px; background: transparent; box-shadow: none; min-height: 24px;
  padding: 2px 4px; font-weight: 600; color: rgba(255,255,255,0.62);
  transition: background-color 250ms ease-out, color 250ms ease-out;
}
.period-picker > button:hover { background-color: rgba(255,255,255,0.06); }
.period-picker > button:checked { background-color: rgba(255,255,255,0.15); color: #faf8ff; }
.big-number { font-size: 2.1em; font-weight: 700; text-shadow: 0 0 18px rgba(255,45,149,0.45); }
.stat-label { font-size: 0.74em; font-weight: 800; color: rgba(255,255,255,0.66); }
.stat-value { font-size: 1.55em; font-weight: 700; }
.arc-used { font-size: 0.74em; font-weight: 800; color: #ffe98a; }
.arc-used.over, .over { color: #ff4d6d; }
.arc-limit { font-size: 0.74em; font-weight: 800; color: rgba(255,255,255,0.66); }
.wordmark { font-size: 1.35em; font-weight: 800; }
.idle-pill, .code-pill { border-radius: 999px; min-height: 30px; }
.idle-pill {
  padding: 0 11px; background-color: rgba(0,0,0,0.22); box-shadow: inset 0 0 0 1px rgba(255,255,255,0.10);
  color: rgba(255,255,255,0.66); font-size: 0.85em; font-weight: 600;
}
.idle-pill image { color: #c3a6ff; }
.code-pill {
  padding: 0 9px; background-color: rgba(0,0,0,0.32);
  box-shadow: 0 0 14px rgba(255,45,149,0.35), inset 0 0 0 1px rgba(255,45,149,0.55);
}
.code-pill label { font-family: monospace; font-size: 0.68em; }
.session-detail { font-size: 0.85em; }
row.status-ok .subtitle { color: #5ce1e6; }
row.status-accent .subtitle { color: #ff7ab8; }
row.status-bad .subtitle { color: #ff4d6d; }
.welcome-hero {
  border-radius: 16px;
  border: 1px solid rgba(255,255,255,0.10);
  background-color: #f2eef6;
}
.welcome-icon {
  filter: drop-shadow(0 12px 24px rgba(24, 16, 36, 0.32));
}
""" + _card_css()


def install(display) -> None:
    provider = Gtk.CssProvider()
    provider.load_from_string(CSS)
    Gtk.StyleContext.add_provider_for_display(display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)


def reduce_motion() -> bool:
    settings = Gtk.Settings.get_default()
    return settings is not None and not settings.get_property("gtk-enable-animations")


def ease(t: float) -> float:
    return 1 - (1 - t) ** 3


def reveal(widgets: list[Gtk.Widget], step_ms: int = 70) -> None:
    """Brings the widgets in from a little below, one after another, as the macOS panel opens."""
    for i, w in enumerate(widgets):
        if reduce_motion():
            w.set_opacity(1)
            continue
        w.set_opacity(0)
        top = w.get_margin_top()

        def frame(v, w=w, top=top):
            w.set_opacity(min(1.0, v * 1.4))
            w.set_margin_top(top + round((1 - v) * 10))

        anim = Adw.TimedAnimation.new(w, 0, 1, 600, Adw.CallbackAnimationTarget.new(frame))
        anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
        GLib.timeout_add(i * step_ms, lambda a=anim: (a.play(), False)[1])


class Meter(Gtk.DrawingArea):
    """A thin bar that fills from the left once shown: share of the period, or a limit used."""

    def __init__(self, color: tuple[float, float, float], fraction: float, delay_ms: int | None = 180):
        """delay_ms None draws it full at once (a refresh, not an opening)."""
        super().__init__(content_height=3, hexpand=True)
        self.color = color
        self.fraction = max(0.0, min(fraction, 1.0))
        self.shown = 1.0 if delay_ms is None or reduce_motion() else 0.0
        self.set_draw_func(self._draw)
        if self.shown == 0:
            anim = Adw.TimedAnimation.new(self, 0, 1, 700, Adw.CallbackAnimationTarget.new(self._set))
            anim.set_easing(Adw.Easing.EASE_OUT_CUBIC)
            GLib.timeout_add(delay_ms, lambda: (anim.play(), False)[1])

    def _set(self, v: float) -> None:
        self.shown = v
        self.queue_draw()

    def _draw(self, _a, cr, w, h):
        cr.set_source_rgba(1, 1, 1, 0.14)
        rounded(cr, 0, 0, w, h)
        cr.fill()
        cr.set_source_rgb(*self.color)
        rounded(cr, 0, 0, max(3, w * self.fraction * self.shown), h)
        cr.fill()


def rounded(cr, x: float, y: float, w: float, h: float) -> None:
    r = min(h / 2, w / 2)
    cr.new_sub_path()
    cr.arc(x + w - r, y + r, r, -1.5708, 1.5708)
    cr.arc(x + r, y + r, r, 1.5708, 4.7124)
    cr.close_path()


def glow_card(style: str, child: Gtk.Widget) -> Gtk.Overlay:
    """A glow card (glow-widgets): its own gradient and corner light, and a soft sheen that follows
    the pointer. GTK has no 3D transform for widgets, so the macOS tilt becomes the sheen alone."""
    card = Gtk.Overlay(css_classes=["glow", style], overflow=Gtk.Overflow.HIDDEN)
    card.set_child(child)
    sheen = Gtk.DrawingArea(can_target=False)
    pointer = {"x": 0.0, "y": 0.0, "on": False}

    def draw(_a, cr, w, h):
        if not pointer["on"]:
            return
        x, y = pointer["x"], pointer["y"]
        g = cairo.RadialGradient(x, y, 0, x, y, max(w, h) * 0.65)
        g.add_color_stop_rgba(0, 1, 1, 1, 0.14)
        g.add_color_stop_rgba(1, 1, 1, 1, 0)
        cr.set_source(g)
        cr.paint()

    def move(_c, x, y):
        pointer.update(x=x, y=y, on=True)
        sheen.queue_draw()

    def leave(_c):
        pointer["on"] = False
        sheen.queue_draw()

    sheen.set_draw_func(draw)
    card.add_overlay(sheen)
    if not reduce_motion():
        motion = Gtk.EventControllerMotion()
        motion.connect("motion", move)
        motion.connect("leave", leave)
        card.add_controller(motion)
    return card


def tile(style: str, icon: str, title: str, *extra: Gtk.Widget) -> tuple[Gtk.Overlay, Gtk.Box]:
    """A titled glow card; returns (card, body). `extra` sits at the right end of the title."""
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=9)
    head = Gtk.Box(spacing=6, css_classes=["tile-title"])
    head.append(Gtk.Image(icon_name=icon, pixel_size=12))
    head.append(Gtk.Label(label=title, xalign=0, hexpand=True))
    for w in extra:
        head.append(w)
    box.append(head)
    body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=9)
    box.append(body)
    return glow_card(style, box), body


def chip(text: str, *classes: str) -> Gtk.Label:
    return Gtk.Label(label=text, css_classes=["chip", "numeric", *classes])
