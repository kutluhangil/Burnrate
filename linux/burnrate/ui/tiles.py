"""Cards below the chart: tools (rows open into details when turned on), projects, limits and
the log coverage line. Everything but the tools card appears only when turned on in Preferences."""

from __future__ import annotations

from datetime import datetime

from gi.repository import Gtk

from .. import fmt
from ..i18n import _, decimal
from ..model import Period, ProviderTotal, QuotaProvider, QuotaReport, QuotaWindow, Snapshot
from .theme import OVER, Meter, chip, tile

GREY = (0.6, 0.6, 0.6)


def label(text: str = "", *classes: str, xalign: float = 0, **kw) -> Gtk.Label:
    lbl = Gtk.Label(label=text, xalign=xalign, **kw)
    for c in classes:
        lbl.add_css_class(c)
    return lbl


def dot(color: tuple[float, float, float], size: int = 8) -> Gtk.DrawingArea:
    area = Gtk.DrawingArea(content_width=size, content_height=size, valign=Gtk.Align.CENTER)

    def draw(_a, cr, w, h):
        cr.set_source_rgb(*color)
        cr.arc(w / 2, h / 2, min(w, h) / 2, 0, 6.2832)
        cr.fill()

    area.set_draw_func(draw)
    return area


def tokens(n: int) -> str:
    return fmt.tokens(n, decimal())


def duration(s: int) -> str:
    return fmt.duration(s, _("h"), _("m"))


class Tools:
    """The tools card. Rows open into token buckets, sessions, top model and 30 days when
    `expandable`; the open rows stay open across refreshes."""

    def __init__(self):
        self.card, self.body = tile("dusk", "view-list-symbolic", _("Tools"))
        self.open: set[str] = set()

    def update(self, s: Snapshot, period: Period, money, expandable: bool, last30: Period | None,
               disabled: list[str], animate: bool) -> None:
        while child := self.body.get_first_child():
            self.body.remove(child)
        for i, p in enumerate(period.by_provider):
            self.body.append(self._row(p, money, expandable, last30, 180 + i * 40 if animate else None))
        if not period.by_provider:
            self.body.append(label(_("No usage in this period."), "dim-label"))
        missing = [fmt.provider_name(pid) for pid in fmt.PROVIDERS
                   if pid not in disabled and s.sources.get(pid) not in (None, "ok")
                   and not any(p.id == pid for p in period.by_provider)]
        if missing:
            self.body.append(label(_("Not found: {names}").format(names=", ".join(missing)), "caption", "dim-label"))
        if s.unpriced_models:
            self.body.append(label(_("No price yet for {models}; counted as tokens only.")
                                   .format(models=", ".join(s.unpriced_models)), "caption", "dim-label", wrap=True))

    def _row(self, p: ProviderTotal, money, expandable: bool, last30: Period | None, delay: int | None) -> Gtk.Box:
        color = fmt.COLORS.get(p.id, GREY)
        row = Gtk.Box(spacing=8)
        row.append(dot(color))
        row.append(label(fmt.provider_name(p.id), "heading"))
        chevron = Gtk.Image(icon_name="pan-down-symbolic" if p.id in self.open else "pan-end-symbolic",
                            pixel_size=10, css_classes=["dim-label"], visible=expandable)
        row.append(chevron)
        row.append(Gtk.Box(hexpand=True))
        cost = _("no price") if p.cost == 0 and p.unpriced_tokens > 0 else \
            "~" + money(p.cost) + ("+" if p.unpriced_tokens > 0 else "")
        row.append(label(cost, "numeric", xalign=1))
        row.append(label(tokens(p.tokens.total), "numeric", "dim-label", xalign=1, width_chars=6))
        row.append(label(duration(p.active_s), "numeric", "dim-label", xalign=1, width_chars=8))
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        if p.top_model:
            box.set_tooltip_text(_("Top model: {m}").format(m=p.top_model))
        box.append(row)
        box.append(Meter(color, p.share, delay))
        if expandable:
            other = next((x for x in last30.by_provider if x.id == p.id), None) if last30 else None
            details = Gtk.Revealer(child=self._details(p, other, money), reveal_child=p.id in self.open,
                                   transition_type=Gtk.RevealerTransitionType.SLIDE_DOWN, transition_duration=250)
            box.append(details)
            click = Gtk.GestureClick()
            click.connect("released", lambda *_a: self._toggle(p.id, details, chevron))
            row.add_controller(click)
            row.set_cursor_from_name("pointer")
        return box

    def _toggle(self, pid: str, details: Gtk.Revealer, chevron: Gtk.Image) -> None:
        opened = pid not in self.open
        self.open.symmetric_difference_update({pid})
        details.set_reveal_child(opened)
        chevron.set_from_icon_name("pan-down-symbolic" if opened else "pan-end-symbolic")

    @staticmethod
    def _details(p: ProviderTotal, last30: ProviderTotal | None, money) -> Gtk.Grid:
        grid = Gtk.Grid(column_spacing=6, row_spacing=3, margin_start=16, column_homogeneous=False)
        pairs = [(_("Input"), tokens(p.tokens.input)), (_("Output"), tokens(p.tokens.output)),
                 (_("Cache read"), tokens(p.tokens.cache_read)), (_("Cache write"), tokens(p.tokens.cache_write)),
                 (_("Sessions"), str(p.sessions)), (_("Top model"), p.top_model or "—")]
        if last30:
            pairs += [(_("30 days"), "~" + money(last30.cost)), (_("Tokens"), tokens(last30.tokens.total))]
        for i, (name, value) in enumerate(pairs):
            col, row = (i % 2) * 2, i // 2
            grid.attach(label(name, "caption", "dim-label"), col, row, 1, 1)
            grid.attach(label(value, "caption", "numeric", hexpand=True, ellipsize=2, max_width_chars=16),
                        col + 1, row, 1, 1)
        return grid


def projects(period: Period, money) -> Gtk.Box | None:
    if not period.projects:
        return None
    card, body = tile("mint", "folder-symbolic", _("Projects"))
    for p in period.projects[:5]:
        row = Gtk.Box(spacing=8)
        dots = Gtk.Box(spacing=2, width_request=18)
        for pid in p.providers:
            dots.append(dot(fmt.COLORS.get(pid, GREY), 5))
        row.append(dots)
        row.append(label(p.name, hexpand=True, ellipsize=2))
        cost = _("no price") if p.cost == 0 and p.unpriced_tokens > 0 else \
            "~" + money(p.cost) + ("+" if p.unpriced_tokens > 0 else "")
        row.append(label(cost, "numeric", xalign=1))
        row.append(label(tokens(p.tokens), "numeric", "dim-label", xalign=1, width_chars=6))
        body.append(row)
    return card


WINDOW_NAMES = {
    "session": "5-hour session", "weekly": "Week", "weekly_opus": "Week, Opus", "weekly_sonnet": "Week, Sonnet",
    "monthly": "Month", "gemini-5h": "Gemini, 5 hours", "gemini-weekly": "Gemini, week",
    "3p-5h": "Claude and GPT, 5 hours", "3p-weekly": "Claude and GPT, week",
}


def quota_problem(p: QuotaProvider) -> str:
    if p.state == "expired":
        return _("sign-in expired; using the tool renews it")
    if p.state == "limited":
        return _("asked to wait; trying again later")
    return p.error or _("could not be read")


def reset_text(when: datetime, now: datetime) -> str:
    seconds = (when - now).total_seconds()
    if seconds <= 0:
        return _("resetting")
    if seconds > 2 * 86400:
        return _("resets {day}").format(day=when.astimezone().strftime("%a %d"))
    return _("resets in {t}").format(t=fmt.reset_in(seconds, _("h"), _("m")))


def quotas(report: QuotaReport, now: datetime, animate: bool) -> Gtk.Box:
    card, body = tile("coral", "power-profile-balanced-symbolic", _("Limits"))
    for p in report.providers:
        windows = p.shown
        if not windows:
            if p.state not in ("ok", "missing"):
                body.append(label(f"{fmt.provider_name(p.id)}: {quota_problem(p)}", "caption", "dim-label", wrap=True))
            continue
        head = Gtk.Box(spacing=6)
        head.append(dot(fmt.COLORS.get(p.id, GREY), 7))
        head.append(label(fmt.provider_name(p.id), "heading"))
        if p.plan:
            head.append(chip(p.plan.capitalize()))
        if p.state != "ok":
            head.append(Gtk.Image(icon_name="view-refresh-symbolic", pixel_size=10, css_classes=["dim-label"],
                                  tooltip_text=quota_problem(p)))
        body.append(head)
        for i, w in enumerate(windows):
            body.append(_window_row(w, fmt.COLORS.get(p.id, GREY), now, 200 + i * 40 if animate else None))
    return card


def _window_row(w: QuotaWindow, color, now: datetime, delay: int | None) -> Gtk.Box:
    over = w.used_percent >= 90
    row = Gtk.Box(spacing=6)
    row.append(label(_(WINDOW_NAMES[w.id]) if w.id in WINDOW_NAMES else w.label, "caption", "dim-label", hexpand=True))
    if w.resets_at:
        row.append(label(reset_text(w.resets_at, now), "caption", "dim-label"))
    row.append(label(f"{round(w.used_percent)}%", "numeric", *(["over"] if over else []), xalign=1, width_chars=5))
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
    box.append(row)
    box.append(Meter(OVER if over else color, w.used_percent / 100, delay))
    return box


def coverage(s: Snapshot) -> Gtk.Label | None:
    parts = []
    for pid in fmt.PROVIDERS:
        n = s.files.get(pid, 0)
        if n > 0:
            skipped = s.skipped.get(pid, 0)
            parts.append(f"{fmt.provider_name(pid)} {n}" + (f" (−{skipped})" if skipped else ""))
    if not parts:
        return None
    return label(_("Log files: {parts}").format(parts=" · ".join(parts)), "caption", "dim-label", ellipsize=3)
