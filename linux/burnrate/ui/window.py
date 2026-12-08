"""Main window: the same content as the macOS panel, on the same Vice City dusk."""

from __future__ import annotations

from datetime import date, datetime

from gi.repository import Adw, Gio, Gtk

from .. import fmt
from ..i18n import _, decimal
from ..model import LAST30, Snapshot
from . import cards, tiles
from .chart import UsageChart
from .theme import chip, glow_card, reveal, tile
from .tiles import duration, label, tokens

PERIOD_NAMES = {"today": "Today", "week": "Week", "month": "Month", LAST30: "30d", "year": "Year", "all": "All"}


def _replace(slot: Gtk.Box, child: Gtk.Widget | None) -> None:
    while old := slot.get_first_child():
        slot.remove(old)
    if child:
        slot.append(child)
    slot.set_visible(child is not None)


class UsageWindow(Adw.ApplicationWindow):
    def __init__(self, app, state):
        super().__init__(application=app, title="Burnrate", default_width=380, default_height=700,
                         css_classes=["vice"])
        self.state = state
        self.period = app.prefs.default_period
        self._chart_key: tuple | None = None
        self._animate = True  # cards fill on opening and on a new period, not on every refresh
        self._working_key: tuple | None | bool = False
        self.open_sessions: set[str] = set()

        header = Adw.HeaderBar()
        header.pack_end(Gtk.MenuButton(icon_name="open-menu-symbolic", menu_model=self._menu_model(),
                                       tooltip_text=_("Menu")))

        self.head = Gtk.Box()
        self.picker = Gtk.Box(css_classes=["period-picker"], homogeneous=True)
        self.toggles: dict[str, Gtk.ToggleButton] = {}

        self.cost = label("", "big-number", "numeric")
        self.summary = Gtk.Box()
        self.stats = Gtk.Box()
        self.hover = label("", "caption", "dim-label", "numeric")
        self.chart = UsageChart(self._hovered)
        self.chart_kind = chip("")
        chart_card, chart_body = tile("ocean", "utilities-system-monitor-symbolic", _("Spend"), self.chart_kind)
        chart_body.set_spacing(4)
        chart_body.append(self.chart)
        chart_body.append(self.hover)

        self.tools = tiles.Tools()
        self.extras = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.value_text = label("", "numeric")
        self.value = glow_card("sunset", self.value_text)
        self.sessions = Gtk.Box()
        self.coverage = Gtk.Box()
        self.updated = label("", "caption", "dim-label")
        self.status = Adw.StatusPage(icon_name="content-loading-symbolic", title=_("Reading your logs…"), vexpand=True)

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.sections = [self.summary, self.stats, chart_card, self.tools.card, self.extras, self.value]
        for w in self.sections:
            self.body.append(w)

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, margin_top=4, margin_bottom=12,
                          margin_start=14, margin_end=14)
        for w in (self.head, self.picker, self.body, self.status, self.sessions, self.coverage, self.updated):
            content.append(w)
        scroller = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, child=content, vexpand=True)
        self.sweep = cards.LightSweep()
        stage = Gtk.Overlay(child=scroller)
        stage.add_overlay(self.sweep)
        view = Adw.ToolbarView(content=stage)
        view.add_top_bar(header)
        self.set_content(view)
        self.refresh()

    def _menu_model(self) -> Gio.Menu:
        m = Gio.Menu()
        actions = Gio.Menu()
        actions.append(_("Refresh"), "app.refresh")
        actions.append(_("Export CSV…"), "app.export-csv")
        actions.append(_("Export JSON…"), "app.export-json")
        m.append_section(None, actions)
        app = Gio.Menu()
        app.append(_("Preferences"), "app.preferences")
        app.append(_("Setup guide"), "app.welcome")
        app.append(_("About Burnrate"), "app.about")
        app.append(_("Quit"), "app.quit")
        m.append_section(None, app)
        return m

    def opened(self) -> None:
        """Called each time the window is shown: the opening light, the cards coming in and the
        bars growing."""
        self._chart_key = None
        self._animate = True
        self.refresh()
        reveal([self.head, self.picker, *self.sections, self.sessions])
        self.sweep.run()

    # Period picker -------------------------------------------------------------

    def _sync_picker(self, ids: list[str]) -> None:
        if list(self.toggles) == ids:
            return
        while child := self.picker.get_first_child():
            self.picker.remove(child)
        self.toggles = {}
        first = None
        for pid in ids:
            b = Gtk.ToggleButton(label=_(PERIOD_NAMES[pid]), active=pid == self.period)
            if first:
                b.set_group(first)
            first = first or b
            b.connect("toggled", self._period_toggled, pid)
            self.picker.append(b)
            self.toggles[pid] = b

    def _period_toggled(self, button, pid):
        if button.get_active() and pid != self.period:
            self.period = pid
            self._animate = True
            self.refresh()

    # Chart readout -------------------------------------------------------------

    def _hovered(self, bar: fmt.Bar | None):
        if bar is None:
            self._axis()
            return
        when = bar.day.strftime("%B %Y") if len(bar.key) == 7 else bar.day.strftime("%a %d %b")
        self.hover.set_label(f"{when}   ~{self.money(bar.cost)} · {tokens(sum(bar.tokens.values()))}")

    def _axis(self):
        bars = self.chart.bars
        if not bars:
            self.hover.set_label("")
            return
        f = "%b %y" if len(bars[0].key) == 7 else "%d %b"
        self.hover.set_label(f"{bars[0].day.strftime(f)}  —  {bars[-1].day.strftime(f)}")

    # Content -------------------------------------------------------------------

    def money(self, usd: float) -> str:
        s = self.state.snapshot
        return fmt.money(usd, decimal(), self.state.prefs.display(s.fx if s else None))

    def refresh(self):
        prefs = self.state.prefs
        ids = prefs.periods
        if self.period not in ids:
            self.period = "today"
        self._sync_picker(ids)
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

        animate = self._animate
        self.cost.set_label("~" + self.money(period.cost))
        budget = {"today": prefs.daily_budget, "month": prefs.monthly_budget}.get(self.period, 0)
        scanning = _("Scanning {p}%").format(p=int(s.scan_progress * 100)) if s.scan_state == "scanning" else None
        _replace(self.summary, cards.summary(self.cost, budget, period.cost, self.money, scanning, animate,
                                                     period.forecast))
        bars = fmt.bars(self.period, s.daily, date.today())
        series = [float(sum(b.tokens.values())) for b in bars]
        _replace(self.stats, cards.stats(period, series, tokens, duration, animate))
        key = (self.period, bars[0].key if bars else None)
        self.chart.set_bars(bars, grow=key != self._chart_key)
        self._chart_key = key
        self.chart_kind.set_label(_("Monthly") if bars and len(bars[0].key) == 7 else _("Daily"))
        self._axis()
        last30 = s.periods.get(LAST30) if prefs.show_provider_details and self.period != LAST30 else None
        self.tools.update(s, period, self.money, prefs.show_provider_details, last30, prefs.disabled, animate)
        self._extras(period)
        self._animate = False

        fallback_start = s.daily[0].date if s.daily else None
        fee = fmt.subscription_fee(prefs.monthly_subscription, period.start, date.today(), fallback_start)
        self.value.set_visible(fee > 0)
        if fee > 0:
            m = period.cost / fee
            mult = (f"{m:.0f}" if m >= 10 else f"{m:.1f}").replace(".", decimal())
            self.value_text.set_label(_("Plans {fee} → {m}× value").format(fee=self.money(fee), m=mult))
        while child := self.coverage.get_first_child():
            self.coverage.remove(child)
        line = tiles.coverage(s) if prefs.show_coverage else None
        if line:
            self.coverage.append(line)
        self._live()

    def _extras(self, period):
        while child := self.extras.get_first_child():
            self.extras.remove(child)
        prefs = self.state.prefs
        if prefs.show_quotas and self.state.quota:
            self.extras.append(tiles.quotas(self.state.quota, datetime.now().astimezone(), self._animate))
        if prefs.show_projects:
            card = tiles.projects(period, self.money)
            if card:
                self.extras.append(card)
        self.extras.set_visible(self.extras.get_first_child() is not None)

    def _live(self):
        """The header (typing while an AI works) and the sessions card follow the activity events."""
        working = max(self.state.working, key=lambda x: x.last_event_at, default=None)
        key = (working.provider, working.project) if working else None
        if key != self._working_key:  # rebuilt only when it changes, so the editor keeps typing
            self._working_key = key
            _replace(self.head, cards.header(working))
        _replace(self.sessions, cards.sessions_card(self.state.sessions, self.open_sessions, duration))
        last = self.state.last_update
        self.updated.set_label(_("Updated {t}").format(t=last.strftime("%H:%M:%S")) if last else "")
