"""Main window: the same content as the macOS panel."""

from __future__ import annotations

from datetime import date, datetime

from gi.repository import Adw, Gtk

from .. import fmt
from ..i18n import _, decimal
from ..model import PERIOD_IDS, LiveSession, Snapshot
from .chart import UsageChart

PERIOD_NAMES = {"today": "Today", "week": "Week", "month": "Month", "year": "Year", "all": "All"}


def money(v: float) -> str:
    return fmt.money(v, decimal())


def tokens(n: int) -> str:
    return fmt.tokens(n, decimal())


def duration(s: int) -> str:
    return fmt.duration(s, _("h"), _("m"))


def dot(color: tuple[float, float, float], size: int = 8) -> Gtk.DrawingArea:
    area = Gtk.DrawingArea(content_width=size, content_height=size, valign=Gtk.Align.CENTER)

    def draw(_a, cr, w, h):
        cr.set_source_rgb(*color)
        cr.arc(w / 2, h / 2, min(w, h) / 2, 0, 6.2832)
        cr.fill()

    area.set_draw_func(draw)
    return area


def share_bar(color: tuple[float, float, float], share: float) -> Gtk.DrawingArea:
    area = Gtk.DrawingArea(content_height=3, hexpand=True)

    def draw(_a, cr, w, h):
        cr.set_source_rgba(1, 1, 1, 0.12)
        cr.rectangle(0, 0, w, h)
        cr.fill()
        cr.set_source_rgb(*color)
        cr.rectangle(0, 0, max(3, w * share), h)
        cr.fill()

    area.set_draw_func(draw)
    return area


def label(text: str = "", *classes: str, xalign: float = 0, **kw) -> Gtk.Label:
    lbl = Gtk.Label(label=text, xalign=xalign, **kw)
    for c in classes:
        lbl.add_css_class(c)
    return lbl


class UsageWindow(Adw.ApplicationWindow):
    def __init__(self, app, state):
        super().__init__(application=app, title="UsageAI Bar", default_width=380, default_height=640)
        self.state = state
        self.period = app.prefs.default_period if app.prefs.default_period in PERIOD_IDS else "today"

        menu = Gtk.PopoverMenu.new_from_model(self._menu_model())
        header = Adw.HeaderBar()
        header.pack_end(Gtk.MenuButton(icon_name="open-menu-symbolic", popover=menu, tooltip_text=_("Menu")))

        self.toggles: dict[str, Gtk.ToggleButton] = {}
        picker = Gtk.Box(css_classes=["linked"], halign=Gtk.Align.FILL, homogeneous=True)
        first = None
        for pid in PERIOD_IDS:
            b = Gtk.ToggleButton(label=_(PERIOD_NAMES[pid]), active=pid == self.period)
            if first:
                b.set_group(first)
            first = first or b
            b.connect("toggled", self._period_toggled, pid)
            picker.append(b)
            self.toggles[pid] = b

        self.cost = label("", "title-1", "numeric")
        self.caption = label("", "dim-label", "numeric", wrap=True)
        self.hover = label("", "caption", "dim-label", "numeric")
        self.chart = UsageChart(self._hovered)
        chart_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, css_classes=["card", "usage-tile"])
        chart_box.append(self.chart)
        chart_box.append(self.hover)

        self.providers = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, css_classes=["card", "usage-tile"])
        self.value = label("", "numeric")
        self.live = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.note = label("", "caption", "dim-label", wrap=True)
        self.updated = label("", "caption", "dim-label")
        self.status = Adw.StatusPage(icon_name="content-loading-symbolic", title=_("Reading your logs…"), vexpand=True)

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        cost_row = Gtk.Box(spacing=8)
        cost_row.append(self.cost)
        cost_row.append(label(_("API equivalent"), "caption", "dim-label", hexpand=True, xalign=1,
                              tooltip_text=_("Estimated from list prices, not a bill.")))
        for w in (cost_row, self.caption, chart_box, self.providers, self.value):
            self.body.append(w)

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, margin_top=12, margin_bottom=12,
                          margin_start=14, margin_end=14)
        for w in (picker, self.body, self.status, self.live, self.note, self.updated):
            content.append(w)
        scroller = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, child=content, vexpand=True)
        view = Adw.ToolbarView(content=scroller)
        view.add_top_bar(header)
        self.set_content(view)
        self.refresh()

    def _menu_model(self):
        from gi.repository import Gio
        m = Gio.Menu()
        m.append(_("Preferences"), "app.preferences")
        m.append(_("About UsageAI Bar"), "app.about")
        m.append(_("Quit"), "app.quit")
        return m

    def _period_toggled(self, button, pid):
        if button.get_active():
            self.period = pid
            self.refresh()

    def _hovered(self, bar: fmt.Bar | None):
        if bar is None:
            self._axis()
            return
        when = bar.day.strftime("%B %Y") if len(bar.key) == 7 else bar.day.strftime("%a %d %b")
        self.hover.set_label(f"{when}   ~{money(bar.cost)} · {tokens(sum(bar.tokens.values()))}")

    def _axis(self):
        bars = self.chart.bars
        if not bars:
            self.hover.set_label("")
            return
        f = "%b %y" if len(bars[0].key) == 7 else "%d %b"
        self.hover.set_label(f"{bars[0].day.strftime(f)}  —  {bars[-1].day.strftime(f)}")

    def refresh(self):
        s: Snapshot | None = self.state.snapshot
        period = s.periods.get(self.period) if s else None
        self.body.set_visible(period is not None)
        self.status.set_visible(period is None)
        problem = self.state.problems.get("core")
        if period is None:
            if problem and s is None:
                self.status.set_icon_name("dialog-warning-symbolic")
                self.status.set_title(problem)
            self._live()
            return

        self.cost.set_label("~" + money(period.cost))
        parts = [f"{tokens(period.tokens.total)} {_('tokens')}", duration(period.active_s),
                 (_("{n} session") if period.sessions == 1 else _("{n} sessions")).format(n=period.sessions)]
        if s.scan_state == "scanning":
            parts.append(_("Scanning {p}%").format(p=int(s.scan_progress * 100)))
        self.caption.set_label("  ·  ".join(parts))
        self.chart.set_bars(fmt.bars(self.period, s.daily, date.today()))
        self._axis()
        self._providers(s, period)

        fee = fmt.subscription_fee(self.state.prefs.monthly_subscription, period.start, date.today())
        self.value.set_visible(fee > 0)
        if fee > 0:
            m = period.cost / fee
            mult = (f"{m:.0f}" if m >= 10 else f"{m:.1f}").replace(".", decimal())
            self.value.set_label(_("Plans {fee} → {m}× value").format(fee=money(fee), m=mult))
        self.note.set_visible(bool(s.unpriced_models))
        self.note.set_label(_("No price yet for {models}; counted as tokens only.")
                            .format(models=", ".join(s.unpriced_models)))
        self._live()

    def _providers(self, s: Snapshot, period):
        while child := self.providers.get_first_child():
            self.providers.remove(child)
        for p in period.by_provider:
            color = fmt.COLORS.get(p.id, (0.6, 0.6, 0.6))
            row = Gtk.Box(spacing=8)
            row.append(dot(color))
            row.append(label(fmt.provider_name(p.id), "heading", hexpand=True))
            if p.cost == 0 and p.unpriced_tokens > 0:
                cost = _("no price")
            else:
                cost = "~" + money(p.cost) + ("+" if p.unpriced_tokens > 0 else "")
            row.append(label(cost, "numeric", xalign=1))
            row.append(label(tokens(p.tokens.total), "numeric", "dim-label", xalign=1, width_chars=6))
            row.append(label(duration(p.active_s), "numeric", "dim-label", xalign=1, width_chars=8))
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
            if p.top_model:
                box.set_tooltip_text(_("Top model: {m}").format(m=p.top_model))
            box.append(row)
            box.append(share_bar(color, p.share))
            self.providers.append(box)
        if not period.by_provider:
            self.providers.append(label(_("No usage in this period."), "dim-label"))
        missing = [fmt.provider_name(pid) for pid in fmt.PROVIDERS
                   if pid not in self.state.prefs.disabled and s.sources.get(pid) not in (None, "ok")
                   and not any(p.id == pid for p in period.by_provider)]
        if missing:
            self.providers.append(label(_("Not found: {names}").format(names=", ".join(missing)), "caption", "dim-label"))

    def _live(self):
        while child := self.live.get_first_child():
            self.live.remove(child)
        now = datetime.now().astimezone()
        working: list[LiveSession] = [x for x in self.state.sessions if x.working]
        for x in working[:3]:
            row = Gtk.Box(spacing=6)
            row.append(dot(fmt.COLORS.get(x.provider, (0.6, 0.6, 0.6)), 6))
            row.append(label(_("Now"), "dim-label"))
            row.append(label(fmt.provider_name(x.provider), "heading"))
            row.append(label("· " + x.project, hexpand=True, ellipsize=3))
            row.append(label(duration(int(max(0, (now - x.started_at).total_seconds()))), "dim-label", "numeric"))
            self.live.append(row)
        self.live.set_visible(bool(working))
        last = self.state.last_update
        self.updated.set_label(_("Updated {t}").format(t=last.strftime("%H:%M:%S")) if last else "")
