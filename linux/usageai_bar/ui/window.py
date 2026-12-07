"""Main window: the same content as the macOS panel, on the same ember backdrop."""

from __future__ import annotations

from datetime import date, datetime

from gi.repository import Adw, Gio, Gtk

from .. import fmt
from ..i18n import _, decimal
from ..model import LAST30, Period, Snapshot
from . import tiles
from .chart import UsageChart
from .theme import chip, reveal
from .tiles import dot, duration, label, tokens

PERIOD_NAMES = {"today": "Today", "week": "Week", "month": "Month", LAST30: "30d", "year": "Year", "all": "All"}


class UsageWindow(Adw.ApplicationWindow):
    def __init__(self, app, state):
        super().__init__(application=app, title="UsageAI Bar", default_width=380, default_height=660,
                         css_classes=["ember"])
        self.state = state
        self.period = app.prefs.default_period
        self._chart_key: tuple | None = None
        self._animate = True  # bars fill on opening and on a new period, not on every refresh

        header = Adw.HeaderBar()
        header.pack_end(Gtk.MenuButton(icon_name="open-menu-symbolic", menu_model=self._menu_model(),
                                       tooltip_text=_("Menu")))

        self.picker = Gtk.Box(css_classes=["period-picker"], homogeneous=True)
        self.toggles: dict[str, Gtk.ToggleButton] = {}

        self.cost = label("", "big-number", "numeric")
        self.chips = Gtk.Box(spacing=5)
        self.hover = label("", "caption", "dim-label", "numeric")
        self.chart = UsageChart(self._hovered)
        chart_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, css_classes=["usage-tile"])
        chart_box.append(self.chart)
        chart_box.append(self.hover)

        self.tools = tiles.Tools()
        self.extras = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.value = label("", "numeric", "usage-tile")
        self.live = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        self.coverage = Gtk.Box()
        self.updated = label("", "caption", "dim-label")
        self.status = Adw.StatusPage(icon_name="content-loading-symbolic", title=_("Reading your logs…"), vexpand=True)

        estimate = chip(_("API equivalent"))
        estimate.set_tooltip_text(_("Estimated from list prices, not a bill."))
        estimate.set_valign(Gtk.Align.CENTER)
        estimate.set_hexpand(True)
        estimate.set_halign(Gtk.Align.END)
        cost_row = Gtk.Box(spacing=8)
        cost_row.append(self.cost)
        cost_row.append(estimate)
        summary = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        summary.append(cost_row)
        summary.append(self.chips)

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.sections = [summary, chart_box, self.tools.card, self.extras, self.value]
        for w in self.sections:
            self.body.append(w)

        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, margin_top=6, margin_bottom=12,
                          margin_start=14, margin_end=14)
        for w in (self.picker, self.body, self.status, self.live, self.coverage, self.updated):
            content.append(w)
        scroller = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, child=content, vexpand=True)
        view = Adw.ToolbarView(content=scroller)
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
        app.append(_("About UsageAI Bar"), "app.about")
        app.append(_("Quit"), "app.quit")
        m.append_section(None, app)
        return m

    def opened(self) -> None:
        """Called each time the window is shown: the opening animation and growing bars."""
        self._chart_key = None
        self._animate = True
        self.refresh()
        reveal([self.picker, *self.sections, self.live])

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

        self.cost.set_label("~" + self.money(period.cost))
        self._chips(s, period)
        bars = fmt.bars(self.period, s.daily, date.today())
        key = (self.period, bars[0].key if bars else None)
        self.chart.set_bars(bars, grow=key != self._chart_key)
        self._chart_key = key
        self._axis()
        last30 = s.periods.get(LAST30) if prefs.show_provider_details and self.period != LAST30 else None
        self.tools.update(s, period, self.money, prefs.show_provider_details, last30, prefs.disabled, self._animate)
        self._extras(period)
        self._animate = False

        fallback_start = s.daily[0].date if s.daily else None
        fee = fmt.subscription_fee(prefs.monthly_subscription, period.start, date.today(), fallback_start)
        self.value.set_visible(fee > 0)
        if fee > 0:
            m = period.cost / fee
            mult = (f"{m:.0f}" if m >= 10 else f"{m:.1f}").replace(".", decimal())
            self.value.set_label(_("Plans {fee} → {m}× value").format(fee=self.money(fee), m=mult))
        while child := self.coverage.get_first_child():
            self.coverage.remove(child)
        line = tiles.coverage(s) if prefs.show_coverage else None
        if line:
            self.coverage.append(line)
        self._live()

    def _chips(self, s: Snapshot, period: Period):
        while child := self.chips.get_first_child():
            self.chips.remove(child)
        self.chips.append(chip(f"{tokens(period.tokens.total)} {_('tokens')}"))
        self.chips.append(chip(duration(period.active_s)))
        self.chips.append(chip((_("{n} session") if period.sessions == 1 else _("{n} sessions"))
                               .format(n=period.sessions)))
        budget = {"today": self.state.prefs.daily_budget, "month": self.state.prefs.monthly_budget}.get(self.period, 0)
        if budget > 0:
            level = fmt.budget_level(period.cost, budget)
            c = chip(_("{p}% of budget").format(p=round(period.cost / budget * 100)),
                     *({100: ["over"], 80: ["warn"]}.get(level, [])))
            c.set_tooltip_text(_("Limit {amount}").format(amount=self.money(budget)))
            self.chips.append(c)
        if s.scan_state == "scanning":
            self.chips.append(label(_("Scanning {p}%").format(p=int(s.scan_progress * 100)), "caption",
                                    hexpand=True, xalign=1))

    def _extras(self, period: Period):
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
        while child := self.live.get_first_child():
            self.live.remove(child)
        now = datetime.now().astimezone()
        working = self.state.working
        for x in working[:3]:
            row = Gtk.Box(spacing=6)
            row.append(dot(fmt.COLORS.get(x.provider, tiles.GREY), 6))
            row.append(label(_("Now"), "dim-label"))
            row.append(label(fmt.provider_name(x.provider), "heading"))
            row.append(label("· " + x.project, hexpand=True, ellipsize=3))
            row.append(label(duration(int(max(0, (now - x.started_at).total_seconds()))), "dim-label", "numeric"))
            self.live.append(row)
        self.live.set_visible(bool(working))
        last = self.state.last_update
        self.updated.set_label(_("Updated {t}").format(t=last.strftime("%H:%M:%S")) if last else "")
