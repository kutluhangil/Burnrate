"""The ember look shared with the macOS panel (orange over near-black), and its animations."""

from __future__ import annotations

from gi.repository import Adw, GLib, Gtk

ACCENT = (1.0, 0.62, 0.30)
OVER = (1.0, 0.42, 0.38)

CSS = """
@define-color accent_bg_color #ff9e4d;
@define-color accent_fg_color #1a0f08;
@define-color accent_color #ffb070;
window.ember {
  background-color: #0d0a09;
  background-image: linear-gradient(180deg, rgba(120,61,26,0.95) 0%, rgba(43,26,15,0.97) 42%, #0d0a09 100%);
  color: #f5f2ef;
}
window.ember headerbar { background: transparent; box-shadow: none; }
.usage-tile {
  padding: 12px;
  border-radius: 14px;
  background-color: rgba(255,255,255,0.05);
  border: 1px solid rgba(255,255,255,0.06);
}
.tile-title { font-size: 0.85em; font-weight: 600; color: rgba(255,255,255,0.62); }
.tile-title image { color: #ff9e4d; }
.chip {
  padding: 2px 8px;
  border-radius: 999px;
  background-color: rgba(255,255,255,0.08);
  font-size: 0.82em;
  font-weight: 600;
}
.chip.warn { color: #ffb070; }
.chip.over { color: #ff6b61; }
.period-picker { padding: 3px; border-radius: 999px; background-color: rgba(255,255,255,0.05); }
.period-picker > button {
  border-radius: 999px; background: transparent; box-shadow: none; min-height: 24px;
  padding: 2px 4px; font-weight: 600; color: rgba(255,255,255,0.62);
  transition: background-color 250ms ease-out, color 250ms ease-out;
}
.period-picker > button:hover { background-color: rgba(255,255,255,0.05); }
.period-picker > button:checked { background-color: rgba(255,255,255,0.13); color: #f5f2ef; }
.big-number { font-size: 2.1em; font-weight: 700; }
.over { color: #ff6b61; }
row.status-ok .subtitle { color: #66d69e; }
row.status-accent .subtitle { color: #ffb070; }
row.status-bad .subtitle { color: #ff6b61; }
.welcome-hero {
  border-radius: 16px;
  border: 1px solid rgba(255,255,255,0.10);
  background-color: #f2eef6;
}
.welcome-icon {
  filter: drop-shadow(0 12px 24px rgba(24, 16, 36, 0.32));
}
"""


def install(display) -> None:
    provider = Gtk.CssProvider()
    provider.load_from_string(CSS)
    Gtk.StyleContext.add_provider_for_display(display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)


def reduce_motion() -> bool:
    settings = Gtk.Settings.get_default()
    return settings is not None and not settings.get_property("gtk-enable-animations")


def reveal(widgets: list[Gtk.Widget], step_ms: int = 35) -> None:
    """Fades the widgets in from a little above, one after another, as the macOS panel opens."""
    for i, w in enumerate(widgets):
        if reduce_motion():
            w.set_opacity(1)
            continue
        w.set_opacity(0)
        top = w.get_margin_top()

        def frame(v, w=w, top=top):
            w.set_opacity(v)
            w.set_margin_top(top + round((1 - v) * 10))

        anim = Adw.TimedAnimation.new(w, 0, 1, 380, Adw.CallbackAnimationTarget.new(frame))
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
        cr.set_source_rgba(1, 1, 1, 0.10)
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


def tile(icon: str, title: str) -> tuple[Gtk.Box, Gtk.Box]:
    """A titled card; returns (card, body)."""
    card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=9, css_classes=["usage-tile"])
    head = Gtk.Box(spacing=6, css_classes=["tile-title"])
    head.append(Gtk.Image(icon_name=icon, pixel_size=12))
    head.append(Gtk.Label(label=title, xalign=0))
    card.append(head)
    body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=9)
    card.append(body)
    return card, body


def chip(text: str, *classes: str) -> Gtk.Label:
    return Gtk.Label(label=text, css_classes=["chip", "numeric", *classes])
