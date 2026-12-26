import MacMonitor
import SwiftUI
import UsageCore

/// Actions the panel asks the app to perform.
public struct PanelActions {
    public var openSettings: () -> Void
    public var quit: () -> Void
    /// Rereads the logs and refreshes prices now.
    public var refresh: () -> Void
    /// Saves the usage history as "csv" or "json".
    public var export: (String) -> Void
    public var openDashboard: () -> Void

    public init(openSettings: @escaping () -> Void, quit: @escaping () -> Void,
                refresh: @escaping () -> Void = {}, export: @escaping (String) -> Void = { _ in },
                openDashboard: @escaping () -> Void = {}) {
        self.openSettings = openSettings
        self.quit = quit
        self.refresh = refresh
        self.export = export
        self.openDashboard = openDashboard
    }
}

/// The panel as the window shows it: the opaque sand ground, and an opening that grows down out
/// of the menu bar. The opening plays once per click on the menu bar item; after that the window
/// only grows or shrinks downward with the page.
public struct PanelRoot: View {
    let panel: PanelView
    let maxHeight: CGFloat
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `maxHeight` is the room below the menu bar on this screen; past it the page scrolls.
    public init(panel: PanelView, maxHeight: CGFloat = .infinity) {
        self.panel = panel
        self.maxHeight = maxHeight
    }

    public var body: some View {
        panel
            .environment(\.panelMaxHeight, maxHeight)
            .sandPanel()
            .scaleEffect(open || reduceMotion ? 1 : 0.94, anchor: .top)
            .offset(y: open || reduceMotion ? 0 : -10)
            .opacity(open ? 1 : 0)
            .task { withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.openSpring) { open = true } }
    }
}

/// The drop-down panel: header and tabs at the top, the footer at the bottom, and between them the
/// page, which scrolls when the screen is too short for it. Overview shows the boxes in the order
/// and selection made in Settings › Layout.
public struct PanelView: View {
    let store: UsageStore
    @Bindable var prefs: Preferences
    let actions: PanelActions
    /// The Mac readings; nil where there is no Mac monitor.
    let mac: MacMonitor?
    let docker: DockerMonitor?
    /// The header's cup; nil hides it.
    let keepAwake: KeepAwake?
    @State private var period: String
    @State private var page: String
    @State private var shown = false
    @State private var scroll = ScrollPosition(edge: .top)
    @Environment(\.panelMaxHeight) private var maxHeight

    /// `page` opens on that page instead of the one the preferences pick.
    public init(store: UsageStore, prefs: Preferences, actions: PanelActions, mac: MacMonitor? = nil,
                docker: DockerMonitor? = nil, keepAwake: KeepAwake? = nil, page: String? = nil) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        self.mac = mac
        self.docker = docker
        self.keepAwake = keepAwake
        _period = State(initialValue: prefs.defaultPeriod)
        _page = State(initialValue: page ?? PanelPage.initial(working: store.leadProvider, follow: prefs.followActiveTool))
    }

    public var body: some View {
        let cards = store.limitCards(network: prefs.showQuotas)
        PanelColumn(spacing: Theme.gap, bottomSpacing: 2, maxHeight: maxHeight - 2 * Theme.padding) {
            let lead = store.working.max { $0.lastEventAt < $1.lastEventAt }
            PanelHeader(working: lead,
                        terminal: TerminalPill.lines(snapshot: store.snapshot, cards: cards, working: lead,
                                                     currency: prefs.display(fx: store.snapshot?.fx)),
                        keepAwake: keepAwake)
                .padding(.horizontal, Theme.padding)
                .reveal(0, shown: shown)
            PanelTabs(selection: $page, left: Self.left(cards), working: Set(store.working.map(\.provider)))
                .padding(.horizontal, Theme.padding)
                .reveal(1, shown: shown)
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gap) {
                    pageContent(cards)
                }
                .padding(.horizontal, Theme.padding)
                .padding(.top, 2)
                .padding(.bottom, 14)
            }
            .scrollPosition($scroll)
            // No scroller: it would take width from the tiles and make them shift as it comes and goes.
            .scrollIndicators(.never)
            // A short fade where the page meets the footer, so scrolled tiles slide under it softly.
            .mask(VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 14)
            })
            .layoutValue(key: PanelScrolls.self, value: true)
            Footer(store: store, actions: actions, copyImage: copyImage)
                .padding(.horizontal, Theme.padding)
                .reveal(9, shown: shown)
        }
        .padding(.vertical, Theme.padding)
        .frame(width: Theme.panelWidth)
        .animation(.smooth(duration: 0.3), value: store.sessions.isEmpty)
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: page)
        .onChange(of: page) { scroll.scrollTo(edge: .top) }
        .environment(\.currency, prefs.display(fx: store.snapshot?.fx))
        .background {
            Button(L("Refresh"), action: actions.refresh).keyboardShortcut("r").opacity(0).allowsHitTesting(false)
            ForEach(Array(PanelPage.all.enumerated()), id: \.offset) { i, id in
                Button(id) { page = id }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                    .opacity(0).allowsHitTesting(false)
            }
        }
        .foregroundStyle(Dot.sandInk)
        .task { shown = true }
    }

    @ViewBuilder private func pageContent(_ cards: [LimitCard]) -> some View {
        if page == PanelPage.overview {
            overview(cards)
        } else if let snapshot = store.snapshot {
            ProviderPage(provider: page, snapshot: snapshot, cards: cards.filter { $0.provider == page },
                         working: store.working.filter { $0.provider == page }.max { $0.lastEventAt < $1.lastEventAt },
                         problem: prefs.showQuotas ? LimitsSection.problems(in: store.quota).first { $0.id == page } : nil,
                         openSettings: actions.openSettings)
                .id(page)
                .transition(.blurReplace)
                .reveal(2, shown: shown)
        } else {
            Placeholder(scanning: true, problem: store.problems["core"])
        }
    }

    /// The period picker, then the boxes the user keeps, in their order; two half-width boxes in a
    /// row share it. Boxes with nothing to show step aside.
    @ViewBuilder private func overview(_ cards: [LimitCard]) -> some View {
        SandPicker(selection: $period, options: prefs.periods.map { ($0, periodName($0)) }).reveal(1, shown: shown)
        let period = store.snapshot?.periods[shownPeriod]
        if period == nil {
            Placeholder(scanning: store.isScanning || store.snapshot == nil, problem: store.problems["core"])
        }
        let problems = prefs.showQuotas ? LimitsSection.problems(in: store.quota) : []
        let tiles = prefs.visibleTiles.filter { has($0, period: period, cards: cards, problems: problems) }
        ForEach(Array(PanelTile.rows(tiles).enumerated()), id: \.element) { i, row in
            Group {
                if row.count == 2 {
                    HStack(alignment: .top, spacing: Theme.gap) {
                        tile(row[0], period: period, cards: cards, problems: problems)
                        tile(row[1], period: period, cards: cards, problems: problems)
                    }
                } else {
                    tile(row[0], period: period, cards: cards, problems: problems)
                }
            }
            .reveal(min(i + 2, 9), shown: shown)
            .transition(.blurReplace.combined(with: .move(edge: .top)))
        }
    }

    private func has(_ tile: PanelTile, period: Snapshot.Period?, cards: [LimitCard], problems: [QuotaReport.Provider]) -> Bool {
        switch tile {
        case .cost, .tokens, .active, .spend, .tools, .coverage: period != nil
        case .limits: !cards.isEmpty || !problems.isEmpty
        case .projects: !(period?.projects.isEmpty ?? true)
        case .sessions: !store.sessions.isEmpty
        case .mac: mac?.snapshot != nil
        case .docker: docker?.report.map { $0.state != "not_installed" } ?? false
        }
    }

    @ViewBuilder private func tile(_ tile: PanelTile, period: Snapshot.Period?, cards: [LimitCard],
                                   problems: [QuotaReport.Provider]) -> some View {
        let snapshot = store.snapshot
        let bars = snapshot.map { ChartSeries.bars(for: shownPeriod, daily: $0.daily) } ?? []
        switch tile {
        case .cost:
            if let period, let snapshot {
                Summary(period: period, budget: budget, scanning: store.isScanning, progress: snapshot.scan.progress)
                if let burst = snapshot.agentBurst { BurstTile(burst: burst) }
            }
        case .limits:
            LimitsSection(cards: cards, problems: problems) { id in
                withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { page = id }
            }
        case .tokens:
            if let period { TokensCard(total: period.tokens.total, series: bars.map { Double($0.tokenTotal) }) }
        case .active:
            if let period { ActiveCard(period: period) }
        case .spend:
            UsageChart(bars: bars, period: shownPeriod)
        case .tools:
            if let period, let snapshot {
                ProviderList(period: period, unpriced: snapshot.coverage.unpricedModels,
                             last30: prefs.showProviderDetails && shownPeriod != Snapshot.last30 ? snapshot.periods[Snapshot.last30] : nil,
                             expandable: prefs.showProviderDetails)
                if prefs.monthlySubscription > 0 {
                    ValueRow(apiCost: period.cost, paid: SubscriptionValue.fee(monthly: prefs.monthlySubscription,
                                                                                start: period.start,
                                                                                fallbackStart: snapshot.daily.first?.date))
                }
            }
        case .projects:
            if let period { ProjectsTile(projects: period.projects) }
        case .sessions:
            SessionsSection(sessions: store.sessions)
        case .mac:
            if let mac, let snapshot = mac.snapshot {
                MacSection(snapshot: snapshot, cpuHistory: mac.cpuHistory, gpuHistory: mac.gpuHistory, open: $prefs.macOpen,
                           statColumns: 3)
            }
        case .docker:
            if let report = docker?.report { DockerSection(report: report) }
        case .coverage:
            if let coverage = snapshot?.coverage { CoverageLine(coverage: coverage) }
        }
    }
}

extension PanelView {
    /// Fraction left of each tool's tightest reading, for the tabs.
    static func left(_ cards: [LimitCard]) -> [String: Double] {
        Dictionary(grouping: cards.filter(\.isReading), by: \.provider).compactMapValues { group in
            LimitBoard.tightest(group).map { max(100 - $0.usedPercent, 0) / 100 }
        }
    }

    /// The selected period, or Today when it was turned off in Settings.
    private var shownPeriod: String { prefs.periods.contains(period) ? period : "today" }

    private func copyImage() {
        guard let p = store.snapshot?.periods[shownPeriod] else { return }
        ShareCard(periodTitle: periodName(shownPeriod), period: p, currency: prefs.display(fx: store.snapshot?.fx))
            .copyToPasteboard()
    }

    /// The limit that matches the shown period, in USD; 0 when there is none.
    private var budget: Double {
        switch shownPeriod {
        case "today": prefs.dailyBudget
        case "month": prefs.monthlyBudget
        default: 0
        }
    }
}

// MARK: Periods

func periodName(_ id: String) -> String {
    switch id {
    case "today": L("Today")
    case "week": L("Week")
    case "month": L("Month")
    case "year": L("Year")
    case Snapshot.last30: L("30d")
    default: L("All")
    }
}

// MARK: Providers

private struct ProviderList: View {
    let period: Snapshot.Period
    let unpriced: [String]
    let last30: Snapshot.Period?
    let expandable: Bool
    @State private var open: Set<String> = []

    var body: some View {
        Tile(title: L("Tools"), chip: period.sessions > 0 ? L("\(period.sessions) sessions") : nil) {
            VStack(spacing: 0) {
                ForEach(Array(period.byProvider.enumerated()), id: \.element.id) { i, p in
                    VStack(alignment: .leading, spacing: 4) {
                        ProviderRow(total: p, expandable: expandable, open: open.contains(p.id))
                            .contentShape(Rectangle())
                            .onTapGesture { if expandable { toggle(p.id) } }
                        if expandable && open.contains(p.id) {
                            ProviderDetail(total: p, last30: last30?.byProvider.first { $0.id == p.id })
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .padding(.vertical, 7)
                    .overlay(alignment: .top) {
                        if i > 0 { Rectangle().fill(Theme.tileStroke).frame(height: 0.5) }
                    }
                }
                if period.byProvider.isEmpty {
                    Text(L("No usage in this period."))
                        .font(Theme.caption)
                        .foregroundStyle(Theme.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !unpriced.isEmpty {
                    Text(L("No price yet for \(unpriced.joined(separator: ", ")); counted as tokens only."))
                        .font(Theme.small)
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            if open.contains(id) { open.remove(id) } else { open.insert(id) }
        }
    }
}

/// A tool: its dot and name, tokens and time in grey, and the cost.
private struct ProviderRow: View {
    let total: Snapshot.ProviderTotal
    var expandable = false
    var open = false
    @Environment(\.currency) private var currency

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Theme.providerColor(total.id)).frame(width: 6, height: 6)
            Text(verbatim: Theme.providerName(total.id)).font(Theme.row).lineLimit(1).fixedSize()
            if expandable {
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
            Spacer(minLength: 4)
            Text(verbatim: Format.tokens(total.tokens.total) + " · " + Format.duration(total.activeS, hour: L("h"), minute: L("m")))
                .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(verbatim: costText).font(Theme.rowValue).contentTransition(.numericText())
                .lineLimit(1).fixedSize()
        }
        .help(total.topModel.map { L("Top model: \($0)") } ?? "")
    }

    private var costText: String {
        if total.cost == 0 && total.unpricedTokens > 0 { return "—" }
        let base = "~" + Format.money(total.cost, in: currency)
        return total.unpricedTokens > 0 ? base + "+" : base
    }
}

// MARK: Subscription value

private struct ValueRow: View {
    let apiCost: Double
    let paid: Double
    @Environment(\.currency) private var currency

    var body: some View {
        if let m = SubscriptionValue.multiple(apiCost: apiCost, paid: paid) {
            HStack(spacing: 6) {
                Image(systemName: "creditcard").font(.system(size: 10)).foregroundStyle(Dot.ink2)
                Text(L("Plans \(Format.money(paid, in: currency)) → \(Format.multiple(m)) value"))
                Spacer()
            }
            .font(Theme.caption)
            .padding(.horizontal, Dot.padding)
            .padding(.vertical, 12)
            .dotTile()
        }
    }
}
