"""The main window: the DotTiles panel of the macOS and Windows apps under GNOME's own title bar.
A header with a tiny terminal and the status, tabs for Overview and each tool, Overview's tiles in
the user's order, a page per tool and a footer."""

from __future__ import annotations

from datetime import date

import time

from gi.repository import Adw, Gio, GLib, Gtk, Pango

from .. import board, fmt, popup as layer
from ..board import PERIOD_NAMES
from ..i18n import _, decimal
from .chart import UsageChart
from .theme import LIVE, OK, OVER, WARN, reduce_motion
from .widgets import Bar, DotMatrix, dot, label, line, mark, rise, tile, tile_label

HALF = ("tokens", "active")


class UsageWindow(Adw.ApplicationWindow):
    SIZE = (400, 780)

    def __init__(self, app, state, popup: bool = False):
        super().__init__(application=app, title="Burnrate", default_width=self.SIZE[0],
                         default_height=self.SIZE[1], css_classes=["dottiles"])
        self.popup = popup
        self.hidden_at = 0.0  # when the drop-down last closed itself (monotonic seconds)
        self.state = state
        # While the ⋮ menu is open the panel is not rebuilt: that would take the menu away under the
        # pointer. A rebuild asked for meanwhile runs once the menu closes.
        self.menu_open = False
        self._stale = False
        self.prefs = state.prefs
        self.tab = "overview"
        self.period = self.prefs.default_period
        self.more_sessions = False
        self.toggles: dict[str, Gtk.ToggleButton] = {}
        self.tabs: dict[str, Gtk.ToggleButton] = {}
        self.cost: DotMatrix | None = None
        self._shown_cost: float | None = None
        self._animate = True
        self._grow = False
        self._term_lines: list[str] = []
        self._term_at = [0, 0, 0]  # line, character, pause
        self._term_timer = 0
        self.term_label: Gtk.Label | None = None

        self.body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, margin_start=14, margin_end=14,
                            margin_top=14 if popup else 4, margin_bottom=14)
        self.scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, vexpand=True, child=self.body)
        view = Adw.ToolbarView(content=self.scroll)
        if popup:
            # The tray drop-down: no title bar, rounded like the macOS panel, closed by Esc or by
            # clicking anywhere else, as a menu would be.
            layer.init(self)
            self.add_css_class("popup")
            view.add_css_class("popup-frame")
            view.set_overflow(Gtk.Overflow.HIDDEN)
            self.connect("notify::is-active", self._on_active)
        else:
            view.add_top_bar(Adw.HeaderBar())
        self.set_content(view)
        self.connect("map", lambda *_a: self._start_terminal())
        self.connect("unmap", lambda *_a: self._stop_terminal())
        self.add_controller(self._shortcuts())
        self.refresh()

    def _on_active(self, *_a) -> None:
        if self.menu_open:
            return  # the drop-down's own menu took the focus
        if not self.is_active() and self.get_visible() and not self.get_visible_dialog():
            self.hidden_at = time.monotonic()
            self.close()

    def _on_menu(self, button, _pspec) -> None:
        self.menu_open = button.get_active()
        if self.menu_open:
            return
        if self._stale:
            self._stale = False
            GLib.idle_add(lambda: self.refresh() and False)
        if self.popup:
            # Closed by a click elsewhere: the focus left with it. Chosen an item: the focus is back.
            GLib.timeout_add(150, lambda: self._on_active() and False)

    def _shortcuts(self) -> Gtk.ShortcutController:
        """Esc closes the window and Ctrl+1–4 open Overview and the tool tabs, as ⌘1–4 do on the Mac.
        In the bubble phase, so an open dialog or menu gets Esc first."""
        keys = Gtk.ShortcutController(propagation_phase=Gtk.PropagationPhase.BUBBLE)

        def add(trigger: str, run) -> None:
            keys.add_shortcut(Gtk.Shortcut(trigger=Gtk.ShortcutTrigger.parse_string(trigger),
                                           action=Gtk.CallbackAction.new(lambda *_a: run() or True)))

        add("Escape", self.escape)
        for n in range(1, 5):
            add(f"<Control>{n}", lambda n=n: self.open_nth_tab(n))
        return keys

    def escape(self) -> None:
        if not self.get_visible_dialog():
            self.close()

    def open_nth_tab(self, n: int) -> None:
        """Ctrl+n: Overview first, then the tool tabs in their order."""
        tabs = ["overview", *self._tool_tabs()]
        if 1 <= n <= len(tabs):
            self.open_tab(tabs[n - 1])

    # Building ---------------------------------------------------------------------------------

    def opened(self) -> None:
        """The window was just shown: the tiles rise in, on the working tool's tab if asked."""
        working = board.working_session(self.state.sessions)
        if self.prefs.open_on_tool and working and working.provider in self._tool_tabs():
            self.tab = working.provider
        self._animate = True
        self.refresh()

    def refresh(self) -> None:
        if self.menu_open:
            self._stale = True
            return
        animate = self._animate and not reduce_motion()
        self._animate = False
        self._grow = animate  # bars and charts grow on opening, a new tab or period, not every update
        scroll = self.scroll.get_vadjustment().get_value()
        while child := self.body.get_first_child():
            self.body.remove(child)
        self.toggles, self.tabs, self.cost = {}, {}, None
        tools = self._tool_tabs()
        if self.tab != "overview" and self.tab not in tools:
            self.tab = "overview"
        sections = [self._header(), self._tabs_bar(tools)]
        s = self.state.snapshot
        if s is None or not s.periods:
            sections.append(self._placeholder())
        elif self.tab == "overview":
            sections += self._overview()
        else:
            sections += self._tool_page(self.tab)
        sections.append(self._footer())
        for w in sections:
            self.body.append(w)
        if animate:
            rise(sections[2:])
        else:
            GLib.idle_add(lambda: self.scroll.get_vadjustment().set_value(scroll) and False)
        self._term_lines = self._terminal_lines()

    def _tool_tabs(self) -> list[str]:
        return board.tool_tabs(self.state.snapshot, self.prefs)

    def _board(self) -> list[board.Board]:
        return board.limit_board(self.state.snapshot, self.state.quota, self.prefs)

    def _currency(self) -> fmt.Currency:
        s = self.state.snapshot
        return self.prefs.display(s.fx if s else None)

    def money(self, usd: float) -> str:
        return fmt.money(usd, decimal(), self._currency())

    def cost_text(self, usd: float, unpriced: int) -> str:
        if usd == 0 and unpriced > 0:
            return _("no price")
        return "~" + self.money(usd) + ("+" if unpriced > 0 else "")

    def tokens(self, n: int) -> str:
        return fmt.tokens(n, decimal())

    def open_tab(self, tab: str) -> None:
        if tab != self.tab:
            self.tab = tab
            self._animate = True
            self.refresh()

    # Header, tabs, footer ---------------------------------------------------------------------

    def _header(self) -> Gtk.Widget:
        w = board.working_session(self.state.sessions)
        sub = (f"{board.project_name(w.project)} · {fmt.provider_name(w.provider)}" if w
               else GLib.DateTime.new_now_local().format("%a %-d %b"))
        brand = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
        brand.append(label("Burnrate", "brand"))
        brand.append(label(sub, "brand-sub", ellipsize=Pango.EllipsizeMode.END))
        self.term_label = label("", "term", lines=2, width_chars=17, max_width_chars=17,
                                ellipsize=Pango.EllipsizeMode.END, valign=Gtk.Align.CENTER)
        self.term_label.set_accessible_role(Gtk.AccessibleRole.PRESENTATION)
        status = Gtk.Box(spacing=5, css_classes=["status"], valign=Gtk.Align.CENTER)
        status.append(dot(LIVE if w else (0.35, 0.3, 0.25, 0.5), 6))
        status.append(label(_("Working") if w else _("Idle")))
        self._show_terminal()
        return line(brand, self.term_label, status)

    def _tabs_bar(self, tools: list[str]) -> Gtk.Widget:
        bar = Gtk.Box(spacing=4, css_classes=["tabs"])
        group = None
        for tid in ["overview", *tools]:
            on = tid == self.tab
            content = Gtk.Box(spacing=6, halign=Gtk.Align.CENTER)
            content.append(Gtk.Image(icon_name="view-grid-symbolic", pixel_size=16) if tid == "overview"
                           else mark(tid, 16))
            name = _("Overview") if tid == "overview" else fmt.provider_name(tid)
            if on:
                content.append(label(name))
            button = Gtk.ToggleButton(child=content, active=on, hexpand=on, tooltip_text=name)
            button.update_property([Gtk.AccessibleProperty.LABEL], [name])
            if group:
                button.set_group(group)
            group = group or button
            button.connect("toggled", lambda b, t=tid: b.get_active() and self.open_tab(t))
            self.tabs[tid] = button
            bar.append(button)
        return bar

    def _footer(self) -> Gtk.Widget:
        updated = self.state.last_update
        text = _("Updated {t}").format(t=updated.strftime("%H:%M")) if updated else ""
        refresh = Gtk.Button(icon_name="view-refresh-symbolic", tooltip_text=_("Refresh") + " (Ctrl+R)",
                             action_name="app.refresh")
        settings = Gtk.Button(icon_name="emblem-system-symbolic", tooltip_text=_("Settings") + " (Ctrl+,)",
                              action_name="app.preferences")
        menu = Gio.Menu()
        menu.append(_("Export CSV…"), "app.export-csv")
        menu.append(_("Export JSON…"), "app.export-json")
        more = Gio.Menu()
        more.append(_("Welcome"), "app.welcome")
        more.append(_("About Burnrate"), "app.about")
        more.append(_("Quit Burnrate"), "app.quit")
        menu.append_section(None, more)
        more_button = Gtk.MenuButton(icon_name="view-more-symbolic", menu_model=menu, tooltip_text=_("More"))
        more_button.connect("notify::active", self._on_menu)
        self.more_button = more_button
        box = line(label(text, "num", hexpand=True), refresh, settings, more_button, spacing=6)
        box.add_css_class("footer")
        return box

    def _placeholder(self) -> Gtk.Widget:
        problem = self.state.problems.get("core")
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10, margin_top=60, css_classes=["placeholder"])
        box.append(Gtk.Image(icon_name="dialog-warning-symbolic" if problem else "document-open-recent-symbolic",
                             pixel_size=28))
        box.append(label(problem or _("Reading your logs…"), xalign=0.5, wrap=True))
        return box

    # The terminal types the panel's own numbers; it runs only while the window is shown.

    def _terminal_lines(self) -> list[str]:
        s = self.state.snapshot
        lines = ["$ burnrate"]
        today = s.periods.get("today") if s else None
        if today:
            lines += [f"{_('today')} ~{self.money(today.cost)}", f"{self.tokens(today.tokens.total)} {_('tokens')}"]
        for b in self._board()[:3]:
            top = max((c for c in b.windows if c.kind != "stale"), key=lambda c: c.used, default=None)
            if top:
                lines.append(f"{fmt.provider_name(b.id)} {board.percent(top.used)}")
        w = board.working_session(self.state.sessions)
        if w:
            lines.append(f"{fmt.provider_name(w.provider)} {_('working')}")
        return lines

    def _show_terminal(self) -> None:
        lines = self._term_lines or self._terminal_lines()
        self._term_lines = lines
        i, ch, _pause = self._term_at
        if i >= len(lines):
            i, ch = 0, 0
            self._term_at = [0, 0, 0]
        if reduce_motion():
            i, ch = len(lines) - 1, len(lines[-1])
        prev = lines[i - 1] if i > 0 else lines[-1]
        if self.term_label is not None:
            self.term_label.set_label(f"{prev}\n{lines[i][:ch]}▍")

    def _start_terminal(self) -> None:
        if not self._term_timer and not reduce_motion():
            self._term_timer = GLib.timeout_add(50, self._type)

    def _stop_terminal(self) -> None:
        if self._term_timer:
            GLib.source_remove(self._term_timer)
            self._term_timer = 0

    def _type(self) -> bool:
        i, ch, pause = self._term_at
        if pause > 0:
            self._term_at[2] = pause - 1
            return True
        lines = self._term_lines or ["$ burnrate"]
        i = i if i < len(lines) else 0
        ch += 1
        if ch >= len(lines[i]):
            self._term_at = [(i + 1) % len(lines), 0, 40 if i + 1 >= len(lines) else 14]
        else:
            self._term_at = [i, ch, 0]
        self._show_terminal()
        return True

    # Overview ---------------------------------------------------------------------------------

    def _overview(self) -> list[Gtk.Widget]:
        s = self.state.snapshot
        ids = [p for p in self.prefs.periods if p in s.periods]
        if self.period not in ids:
            self.period = self.prefs.default_period if self.prefs.default_period in ids else "today"
        p = s.periods[self.period]
        out: list[Gtk.Widget] = [self._period_picker(ids)]
        build = {
            "cost": lambda: self._cost_tile(p), "limits": self._limits_tile, "tokens": lambda: self._tokens_tile(p),
            "active": lambda: self._active_tile(p), "spend": lambda: self._spend_tile(), "tools": lambda: self._tools_tile(p),
            "projects": lambda: self._projects_tile(p), "sessions": self._sessions_tile, "docker": self._docker_tile,
            "coverage": self._coverage_tile,
        }
        half = None
        for tid in self.prefs.shown_tiles:
            el = build[tid]()
            if el is None:
                continue
            if tid in HALF:
                if half is None:
                    half = el
                    continue
                row = Gtk.Box(spacing=10, homogeneous=True)
                row.append(half)
                row.append(el)
                out.append(row)
                half = None
                continue
            if half is not None:
                out.append(half)
                half = None
            out.append(el)
            if tid == "cost" and s.burst:  # under the cost, as on the Mac: a sub-agent hour well above the usual
                out.append(self._burst_tile(s.burst, named=True))
        if half is not None:
            out.append(half)
        return out

    def _burst_tile(self, burst, named: bool = False) -> Gtk.Widget:
        """Sub-agent tokens of the last hour against the usual agent hour; on Overview it names the tool."""
        factor = f"{burst.factor:.1f}".replace(".", decimal())
        title = tile_label(_("Sub-agents"), fmt.provider_name(burst.provider)) if named else tile_label(_("Sub-agents"))
        return tile(title, label(
            _("{n} tokens in the last hour, {f}× your usual agent hour").format(n=self.tokens(burst.tokens), f=factor),
            "say", wrap=True))

    def _period_picker(self, ids: list[str]) -> Gtk.Widget:
        box = Gtk.Box(spacing=2, homogeneous=True, css_classes=["seg"])
        group = None
        for pid in ids:
            button = Gtk.ToggleButton(label=_(PERIOD_NAMES[pid]), active=pid == self.period)
            if group:
                button.set_group(group)
            group = group or button
            button.connect("toggled", self._pick_period, pid)
            self.toggles[pid] = button
            box.append(button)
        return box

    def _pick_period(self, button: Gtk.ToggleButton, pid: str) -> None:
        if button.get_active() and pid != self.period:
            self.period = pid
            self._animate = True
            GLib.idle_add(lambda: self.refresh() and False)
            # Tests and keyboard users read the new cost at once.
            p = self.state.snapshot.periods[pid]
            if self.cost is not None:
                self.cost.set_text(self._cost_string(p.cost, p.unpriced_tokens))

    def _cost_string(self, usd: float, unpriced: int) -> str:
        return f"~{self.money(usd)}{'+' if unpriced > 0 else ''}"

    def _cost_tile(self, p) -> Gtk.Widget:
        text = self._cost_string(p.cost, p.unpriced_tokens)
        notes = []
        if self.period == "month" and p.forecast:
            notes.append(_("On pace for ~{c} this month").format(c=self.money(p.forecast)))
        budget = {"today": self.prefs.daily_budget, "month": self.prefs.monthly_budget}.get(self.period, 0)
        over = budget > 0 and p.cost >= budget
        if budget > 0:
            notes.append(_("{p} of the budget").format(p=board.percent(p.cost / budget * 100)))
        fee = fmt.subscription_fee(self.prefs.monthly_subscription, p.start, date.today(),
                                   self.state.snapshot.daily[0].date if self.state.snapshot.daily else None)
        if fee > 0:
            m = p.cost / fee
            mult = f"{m:.0f}" if m >= 10 else f"{m:.1f}"
            notes.append(_("plans paid back {m}×").format(m=mult.replace(".", decimal())))
        self.cost = DotMatrix(text, 6, 330, over=over)
        if self._shown_cost is not None and self._shown_cost != p.cost:
            unpriced = p.unpriced_tokens
            self.cost.count(self._shown_cost, p.cost, lambda v: self._cost_string(v, unpriced))
        self._shown_cost = p.cost
        snap = self.state.snapshot
        scanning = None
        if snap.scan_state != "ready":  # the first scan is still reading the logs, as the Mac shows it
            scanning = label(_("Scanning {p}%").format(p=int(snap.scan_progress * 100)), "foot", "scanning")
        return tile(tile_label(_("API list price"), _(PERIOD_NAMES[self.period])), self.cost,
                    label(" · ".join(notes), "foot", wrap=True) if notes else None, scanning, spacing=8)

    def _limits_tile(self) -> Gtk.Widget | None:
        boards = [b for b in self._board() if b.id in board.TOOL_TABS or any(c.kind != "derived" for c in b.windows)]
        tools = self._tool_tabs()
        cards = [next((b for b in boards if b.id == t), board.Board(t, None, [])) for t in tools]
        cards += [b for b in boards if b.id not in tools]
        if not cards:
            return None
        grid = Gtk.Box(spacing=8, homogeneous=True)
        statusline = self.state.statusline or {}
        for b in cards[:3]:
            rows = []
            for c in b.windows[:3]:
                used = min(100.0, c.used)
                tight = c.used >= 90
                value = label(board.percent(c.used), "val", *(["over"] if tight else []))
                if c.kind == "stale":
                    value.set_opacity(0.5)
                row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
                row.append(line(label(board.window_short(c), "sub", hexpand=True, ellipsize=Pango.EllipsizeMode.END),
                                value, spacing=4))
                row.append(Bar(used / 100, OVER if tight else fmt.COLORS.get(b.id, (0.6, 0.6, 0.6)),
                               animate=self._grow))
                tip = [board.window_title(c), _("{u} used, {l} left").format(u=board.percent(used),
                                                                           l=board.percent(100 - used))]
                if c.resets:
                    tip.append(board.reset_text(c.resets))
                if c.kind in board.KIND_BADGE:
                    tip.append(_(board.KIND_BADGE[c.kind]))
                row.set_tooltip_text(" · ".join(tip))
                rows.append(row)
            if not rows:
                none = (_("Allow the status line in Settings") if b.id == "claude" and not statusline.get("installed")
                        else _("No reading yet"))
                rows.append(label(none, "note", wrap=True))
            click = ((lambda t=b.id: self.open_tab(t)) if b.id in tools
                     else (lambda: self.get_application().show_preferences("limits")) if b.id == "claude" else None)
            el = tile(tile_label(fmt.provider_name(b.id), icon=mark(b.id, 13)), *rows, click=click)
            grid.append(el)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        box.append(line(label(_("Limits"), "sect", hexpand=True), label(_("used"), "sect")))
        box.append(grid)
        return box

    def _tokens_tile(self, p) -> Gtk.Widget:
        foot = f"{_('out')} {self.tokens(p.tokens.output)} · {_('cache')} " \
               f"{self.tokens(p.tokens.cache_read + p.tokens.cache_write)}"
        return tile(tile_label(_("Tokens")), DotMatrix(self.tokens(p.tokens.total), 4, 140),
                    label(foot, "foot", ellipsize=Pango.EllipsizeMode.END))

    def _active_tile(self, p) -> Gtk.Widget:
        h, m = p.active_s // 3600, p.active_s % 3600 // 60
        return tile(tile_label(_("Active time")), DotMatrix(f"{h}h {m}m" if h else f"{m}m", 4, 140),
                    label(_("{n} sessions").format(n=p.sessions), "foot"))

    def _describe(self, ids: list[str]):
        def describe(bar: fmt.Bar) -> str:
            when = GLib.DateTime.new_local(bar.day.year, bar.day.month, bar.day.day, 12, 0, 0)
            name = when.format("%B %Y") if len(bar.key) == 7 else when.format("%a %-d %b")
            cost = sum(bar.costs.get(i, 0) for i in ids)
            toks = sum(bar.tokens.get(i, 0) for i in ids)
            return f"{name}\n~{self.money(cost)} · {self.tokens(toks)}"
        return describe

    def _chart(self, period: str, ids: list[str] | None = None, height: int = 88) -> list[Gtk.Widget]:
        bars = fmt.bars(period, self.state.snapshot.daily, date.today())
        ids = ids or [pid for pid in board.ORDER if any(b.costs.get(pid, 0) > 0 for b in bars)]
        out: list[Gtk.Widget] = [UsageChart(bars, ids, self._describe(ids), height, animate=self._grow)]
        if len(bars) > 1:
            def name(b: fmt.Bar) -> str:
                d = GLib.DateTime.new_local(b.day.year, b.day.month, b.day.day, 12, 0, 0)
                return d.format("%b") if len(b.key) == 7 else d.format("%-d %b")
            out.append(line(label(name(bars[0]), "axis", hexpand=True), label(name(bars[-1]), "axis")))
        return out

    def _spend_tile(self) -> Gtk.Widget:
        trail = _("14 days") if self.period == "today" else _(PERIOD_NAMES[self.period])
        return tile(tile_label(_("Spend"), trail), *self._chart(self.period))

    def _tools_tile(self, p) -> Gtk.Widget:
        tools = self._tool_tabs()
        rows = []
        for x in p.by_provider:
            opens = x.id in tools
            row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
            row.append(line(mark(x.id), label(fmt.provider_name(x.id), "name", hexpand=True),
                            label(self.cost_text(x.cost, x.unpriced_tokens), "val"),
                            label(self.tokens(x.tokens.total), "sub", width_chars=5, xalign=1)))
            row.append(Bar(x.share, fmt.COLORS.get(x.id, (0.6, 0.6, 0.6)), animate=self._grow))
            if x.top_model:
                row.set_tooltip_text(_("Top model: {m}").format(m=x.top_model))
            if opens:
                click = Gtk.GestureClick()
                click.connect("released", lambda *_a, t=x.id: self.open_tab(t))
                row.add_controller(click)
            rows.append(row)
        if not p.by_provider:
            rows.append(label(_("No usage in this period."), "note"))
        unpriced = self.state.snapshot.unpriced_models
        if unpriced:
            rows.append(label(_("No price yet for {models}; counted as tokens only.").format(
                models=", ".join(unpriced)), "note", wrap=True))
        return tile(tile_label(_("Tools")), *rows, spacing=10)

    def _projects_tile(self, p) -> Gtk.Widget | None:
        if not p.projects:
            return None
        rows = []
        for x in p.projects[:5]:
            dots = Gtk.Box(spacing=3)
            for pid in x.providers:
                dots.append(dot(fmt.COLORS.get(pid, (0.6, 0.6, 0.6)), 7))
            rows.append(line(dots, label(board.project_name(x.name), "name", hexpand=True,
                                         ellipsize=Pango.EllipsizeMode.END),
                             label(self.cost_text(x.cost, x.unpriced_tokens), "val"),
                             label(self.tokens(x.tokens), "sub", width_chars=5, xalign=1)))
        return tile(tile_label(_("Projects"), _(PERIOD_NAMES[self.period])), *rows, spacing=8)

    def _sessions_tile(self) -> Gtk.Widget | None:
        live = sorted(self.state.sessions, key=lambda x: (not x.working, -x.last_event_at.timestamp()))
        rows = []
        for x in live:
            since = x.started_at if x.working else x.last_event_at
            took = board.duration(board.since(since))
            row = line(dot(fmt.COLORS.get(x.provider, (0.6, 0.6, 0.6)) if x.working else (1, 1, 1, 0.3), 7),
                       label(board.project_name(x.project), "name", hexpand=True, ellipsize=Pango.EllipsizeMode.END),
                       label(x.branch, "sub", ellipsize=Pango.EllipsizeMode.END, max_width_chars=14) if x.branch else None,
                       label(took if x.working else _("idle {t}").format(t=took), "val" if x.working else "sub"))
            row.set_tooltip_text(" · ".join(filter(None, (fmt.provider_name(x.provider), x.branch, x.client))))
            rows.append(row)
        for r in self.state.snapshot.recent:
            if any(s.provider == r.provider and s.project == r.project for s in live):
                continue
            row = line(dot(fmt.COLORS.get(r.provider, (0.6, 0.6, 0.6)), 7),
                       label(board.project_name(r.project), "name", hexpand=True, ellipsize=Pango.EllipsizeMode.END),
                       label(self.cost_text(r.cost, r.unpriced_tokens), "val"),
                       label(board.ago(r.last_at), "sub", width_chars=9, xalign=1))
            if r.model:
                row.set_tooltip_text(r.model)
            rows.append(row)
        if not rows:
            return None
        shown = rows[:10 if self.more_sessions else 3]
        working = sum(1 for x in live if x.working)
        trail = _("{n} working").format(n=working) if working else None
        toggle = None
        if len(rows) > 3:
            text = _("Show less") if self.more_sessions else _("{n} more").format(n=min(10, len(rows)) - 3)
            toggle = Gtk.Button(label=text, css_classes=["more"], halign=Gtk.Align.START)
            toggle.connect("clicked", lambda *_a: self._toggle_sessions())
        return tile(tile_label(_("Sessions"), trail), *shown, toggle, spacing=8)

    def _toggle_sessions(self) -> None:
        self.more_sessions = not self.more_sessions
        self.refresh()

    def _docker_tile(self) -> Gtk.Widget | None:
        d = self.state.docker
        if not d or d.get("state") == "not_installed":
            return None
        icon = Gtk.Image(icon_name="package-x-generic-symbolic", pixel_size=13)
        if d.get("state") != "running":
            return tile(tile_label(_("Docker"), icon=icon), label(_("Docker is not running."), "foot"))
        containers = d.get("containers") or []
        running = sum(1 for c in containers if c.get("state") == "running")
        projects = sorted(d.get("projects") or [], key=lambda x: (not x.get("unhealthy"),
                                                                  x.get("running") == x.get("containers")))
        rows = []
        for x in projects[:5]:
            color = (OVER if x.get("unhealthy") else OK if x.get("running") == x.get("containers")
                     else WARN if x.get("running") else (1, 1, 1, 0.3))
            badge = None
            if x.get("unhealthy"):
                badge = label(_("{n} unhealthy").format(n=x["unhealthy"]), "badge", "over")
            rows.append(line(dot(color, 7), label(x.get("name") or _("Other containers"), "name", hexpand=True,
                                                  ellipsize=Pango.EllipsizeMode.END),
                             badge, label(f"{x.get('running', 0)}/{x.get('containers', 0)}", "val")))
        if len(projects) > 5:
            rows.append(label(_("{n} more projects").format(n=len(projects) - 5), "note"))
        if not rows:
            rows.append(label(_("No containers."), "note"))
        return tile(tile_label(_("Docker"), _("{n} running").format(n=running), icon), *rows, spacing=8)

    def _coverage_tile(self) -> Gtk.Widget | None:
        s = self.state.snapshot
        parts = []
        for pid in board.ORDER:
            n = s.files.get(pid, 0)
            if n:
                skipped = s.skipped.get(pid, 0)
                parts.append(f"{fmt.provider_name(pid)} {n}" + (f" (−{skipped})" if skipped else ""))
        if not parts:
            return None
        return tile(tile_label(_("Log coverage"), icon=Gtk.Image(icon_name="text-x-generic-symbolic", pixel_size=13)),
                    label(_("Log files: {list}").format(list=" · ".join(parts)), "foot", wrap=True))

    # A tool's page ----------------------------------------------------------------------------

    def _tool_page(self, pid: str) -> list[Gtk.Widget]:
        s = self.state.snapshot
        b = next((x for x in self._board() if x.id == pid), None)
        cards = b.windows if b else []
        text, tone = board.tool_sentence(cards)
        plan = label(b.plan.capitalize(), "badge") if b and b.plan else None
        top = tile(line(mark(pid), label(fmt.provider_name(pid), "label", hexpand=True), plan, spacing=6),
                   label(text, "say", *(["over"] if tone == "over" else ["warn"] if tone == "warn" else []),
                         wrap=True, margin_top=4), spacing=6)
        for c in cards:
            left = max(0.0, 100 - c.used)
            badge = None
            if c.kind in board.KIND_BADGE:
                badge = label(_(board.KIND_BADGE[c.kind]), "badge", *(["live"] if c.kind == "live" else []))
            win = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4, margin_top=8)
            win.append(line(label(board.window_title(c), "name", hexpand=True, ellipsize=Pango.EllipsizeMode.END),
                            badge, label(_("{p} left").format(p=board.percent(left)), "val"), spacing=6))
            win.append(Bar(min(100.0, c.used) / 100, OVER if c.used >= 90 else fmt.COLORS.get(pid, (0.6, 0.6, 0.6)),
                           thick=True, animate=self._grow))
            win.append(label(board.reset_text(c.resets) if c.resets else _("rolling window"), "pace"))
            pace = board.tempo(c)
            if c.pace and c.kind != "stale":
                if c.pace.exhausts_at and c.pace.risk != "healthy":
                    win.append(label(_("at this pace full {t}").format(t=board.when(c.pace.exhausts_at)), "pace", "warn"))
                else:
                    win.append(label(_("→ {p} at the reset").format(
                        p=board.percent(min(999, c.pace.projected_percent))), "pace"))
            elif pace is not None and abs(pace) >= 5:
                text = _("{p} ahead of the clock") if pace > 0 else _("{p} behind the clock")
                win.append(label(text.format(p=board.percent(abs(pace))), "pace", *(["warn"] if pace > 0 else [])))
            top.append(win)
        if pid == "claude" and not any(c.kind == "measured" for c in cards) \
                and not (self.state.statusline or {}).get("installed"):
            allow = Gtk.Button(label=_("Allow…"), css_classes=["accent-pill"], valign=Gtk.Align.CENTER)
            allow.connect("clicked", lambda *_a: self.get_application().show_preferences("limits"))
            top.append(line(label(_("Claude's limits are read from its status line once you allow it."), "note",
                                  wrap=True, hexpand=True), allow, spacing=10))
        out: list[Gtk.Widget] = [top]

        today = next((x for x in s.periods["today"].by_provider if x.id == pid), None)
        last30 = next((x for x in s.periods["last30"].by_provider if x.id == pid), None) if "last30" in s.periods else None
        main = next((c for c in cards if c.spend), None)
        stats = Gtk.Box(homogeneous=True, spacing=6)
        for name, value in ((_("Today"), self.cost_text(today.cost, today.unpriced_tokens) if today else "—"),
                            (_("This window"), self.cost_text(main.spend[0].cost, main.spend[0].unpriced_tokens)
                             if main else "—"),
                            (_("30 days"), self.cost_text(last30.cost, last30.unpriced_tokens) if last30 else "—")):
            cell = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            cell.append(label(name, "stat-label"))
            cell.append(label(value, "stat-value"))
            stats.append(cell)
        out.append(tile(stats))

        bars = fmt.bars("last30", s.daily, date.today())
        if any(b.costs.get(pid, 0) > 0 for b in bars):
            out.append(tile(tile_label(_("Last 30 days")), *self._chart("last30", [pid], 54)))

        if main and len(main.spend) > 1:
            rows = [line(label(board.window_spend_start(x, i == 0), "name", hexpand=True),
                         label(self.cost_text(x.cost, x.unpriced_tokens), "val"),
                         label(self.tokens(x.tokens), "sub", width_chars=5, xalign=1))
                    for i, x in enumerate(main.spend)]
            out.append(tile(tile_label(_("Last windows"), board.window_title(main)), *rows, spacing=8))

        if s.burst and s.burst.provider == pid:
            out.append(self._burst_tile(s.burst))

        recent = [r for r in s.recent if r.provider == pid][:5]
        if recent:
            rows = []
            for r in recent:
                model = r.model.removeprefix("claude-").removeprefix("gemini-") if r.model else None
                row = line(label(board.project_name(r.project), "name", hexpand=True, ellipsize=Pango.EllipsizeMode.END),
                           label(model, "sub", ellipsize=Pango.EllipsizeMode.END, max_width_chars=14) if model else None,
                           label(self.cost_text(r.cost, r.unpriced_tokens), "val"),
                           label(board.ago(r.last_at), "sub", width_chars=9, xalign=1))
                if r.model:
                    row.set_tooltip_text(r.model)
                rows.append(row)
            out.append(tile(tile_label(_("Recent sessions")), *rows, spacing=8))
        return out
