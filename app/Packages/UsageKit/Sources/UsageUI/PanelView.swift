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
/// of the menu bar.
public struct PanelRoot: View {
    let panel: PanelView
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(panel: PanelView) {
        self.panel = panel
    }

    public var body: some View {
        panel
            .sandPanel()
            .scaleEffect(open || reduceMotion ? 1 : 0.94, anchor: .top)
            .offset(y: open || reduceMotion ? 0 : -10)
            .opacity(open ? 1 : 0)
            .task { withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.openSpring) { open = true } }
    }
}

/// The drop-down panel, top to bottom: header, period picker, cost, limits, tokens and time,
/// spend, tools, sessions, this Mac, footer.
public struct PanelView: View {
    let store: UsageStore
    @Bindable var prefs: Preferences
    let actions: PanelActions
    /// The Mac readings; nil where there is no Mac monitor.
    let mac: MacMonitor?
    let docker: DockerMonitor?
    @State private var period: String
    @State private var page: String
    @State private var shown = false

    /// `page` opens on that page instead of the one the preferences pick.
    public init(store: UsageStore, prefs: Preferences, actions: PanelActions, mac: MacMonitor? = nil,
                docker: DockerMonitor? = nil, page: String? = nil) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        self.mac = mac
        self.docker = docker
        _period = State(initialValue: prefs.defaultPeriod)
        _page = State(initialValue: page ?? PanelPage.initial(working: store.leadProvider, follow: prefs.followActiveTool))
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            PanelHeader(working: store.working.max { $0.lastEventAt < $1.lastEventAt }).reveal(0, shown: shown)
            let cards = store.limitCards(network: prefs.showQuotas)
            PanelTabs(selection: $page, left: Self.left(cards), working: Set(store.working.map(\.provider)))
                .reveal(1, shown: shown)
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
            Footer(store: store, actions: actions, copyImage: copyImage).reveal(9, shown: shown)
        }
        .animation(.smooth(duration: 0.3), value: store.sessions.isEmpty)
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: page)
        .environment(\.currency, prefs.display(fx: store.snapshot?.fx))
        .background {
            Button(L("Refresh"), action: actions.refresh).keyboardShortcut("r").opacity(0).allowsHitTesting(false)
            ForEach(Array(PanelPage.all.enumerated()), id: \.offset) { i, id in
                Button(id) { page = id }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                    .opacity(0).allowsHitTesting(false)
            }
        }
        .padding(Theme.padding)
        .frame(width: Theme.panelWidth)
        .foregroundStyle(Dot.sandInk)
        .task { shown = true }
    }

    /// Every tool for the chosen period, then this Mac and Docker.
    @ViewBuilder private func overview(_ cards: [LimitCard]) -> some View {
        SandPicker(selection: $period, options: prefs.periods.map { ($0, periodName($0)) }).reveal(1, shown: shown)
        if let snapshot = store.snapshot, let p = snapshot.periods[shownPeriod] {
            let bars = ChartSeries.bars(for: shownPeriod, daily: snapshot.daily)
            Summary(period: p, budget: budget, scanning: store.isScanning, progress: snapshot.scan.progress)
                .reveal(2, shown: shown)
            let problems = prefs.showQuotas ? LimitsSection.problems(in: store.quota) : []
            if !cards.isEmpty || !problems.isEmpty {
                LimitsSection(cards: cards, problems: problems).reveal(3, shown: shown)
            }
            if let burst = snapshot.agentBurst {
                BurstTile(burst: burst).reveal(3, shown: shown)
            }
            HStack(alignment: .top, spacing: Theme.gap) {
                TokensCard(total: p.tokens.total, series: bars.map { Double($0.tokenTotal) })
                ActiveCard(period: p)
            }
            .reveal(4, shown: shown)
            UsageChart(bars: bars, period: shownPeriod)
                .reveal(5, shown: shown)
            ProviderList(period: p, unpriced: snapshot.coverage.unpricedModels,
                         last30: prefs.showProviderDetails && shownPeriod != Snapshot.last30 ? snapshot.periods[Snapshot.last30] : nil,
                         expandable: prefs.showProviderDetails)
                .reveal(6, shown: shown)
            if prefs.showProjects && !p.projects.isEmpty {
                ProjectsTile(projects: p.projects).reveal(7, shown: shown)
            }
            if prefs.monthlySubscription > 0 {
                ValueRow(apiCost: p.cost, paid: SubscriptionValue.fee(monthly: prefs.monthlySubscription,
                                                                      start: p.start,
                                                                      fallbackStart: snapshot.daily.first?.date))
                    .reveal(7, shown: shown)
            }
        } else {
            Placeholder(scanning: store.isScanning || store.snapshot == nil, problem: store.problems["core"])
        }
        if !store.sessions.isEmpty {
            SessionsSection(sessions: store.sessions)
                .reveal(8, shown: shown)
                .transition(.blurReplace.combined(with: .move(edge: .top)))
        }
        if prefs.showMac, let mac, let snapshot = mac.snapshot {
            MacSection(snapshot: snapshot, cpuHistory: mac.cpuHistory, gpuHistory: mac.gpuHistory, open: $prefs.macOpen)
                .reveal(9, shown: shown)
        }
        if prefs.showDocker, let report = docker?.report, report.state != "not_installed" {
            DockerSection(report: report).reveal(9, shown: shown)
        }
        if prefs.showCoverage, let coverage = store.snapshot?.coverage {
            CoverageLine(coverage: coverage).reveal(9, shown: shown)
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
