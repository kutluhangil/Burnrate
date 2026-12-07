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

    public init(openSettings: @escaping () -> Void, quit: @escaping () -> Void,
                refresh: @escaping () -> Void = {}, export: @escaping (String) -> Void = { _ in }) {
        self.openSettings = openSettings
        self.quit = quit
        self.refresh = refresh
        self.export = export
    }
}

/// The panel as the window shows it: frosted backdrop, and an opening that grows down out of the
/// menu bar as if from nothing.
public struct PanelRoot: View {
    let panel: PanelView
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(panel: PanelView) {
        self.panel = panel
    }

    public var body: some View {
        panel
            .frostedPanel()
            .scaleEffect(open || reduceMotion ? 1 : 0.9, anchor: .top)
            .offset(y: open || reduceMotion ? 0 : -14)
            .opacity(open ? 1 : 0)
            .task { withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.openSpring) { open = true } }
    }
}

/// The drop-down panel: period picker, total, chart, providers, live sessions.
public struct PanelView: View {
    let store: UsageStore
    let prefs: Preferences
    let actions: PanelActions
    @State private var period: String
    @State private var shown = false

    public init(store: UsageStore, prefs: Preferences, actions: PanelActions) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        _period = State(initialValue: prefs.defaultPeriod)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            PeriodPicker(selection: $period, ids: prefs.periods).reveal(0, shown: shown)
            if let snapshot = store.snapshot, let p = snapshot.periods[shownPeriod] {
                Summary(period: p, budget: budget, scanning: store.isScanning, progress: snapshot.scan.progress)
                    .reveal(1, shown: shown)
                UsageChart(bars: ChartSeries.bars(for: shownPeriod, daily: snapshot.daily), period: shownPeriod, shown: shown)
                    .reveal(2, shown: shown)
                ProviderList(period: p, unpriced: snapshot.coverage.unpricedModels,
                             last30: prefs.showProviderDetails && shownPeriod != Snapshot.last30 ? snapshot.periods[Snapshot.last30] : nil,
                             expandable: prefs.showProviderDetails)
                    .reveal(3, shown: shown)
                if prefs.showQuotas, let quota = store.quota {
                    QuotaTile(report: quota).reveal(4, shown: shown)
                }
                if prefs.showProjects && !p.projects.isEmpty {
                    ProjectsTile(projects: p.projects).reveal(4, shown: shown)
                }
                if prefs.monthlySubscription > 0 {
                    ValueRow(apiCost: p.cost, paid: SubscriptionValue.fee(monthly: prefs.monthlySubscription,
                                                                          start: p.start,
                                                                          fallbackStart: snapshot.daily.first?.date))
                        .reveal(4, shown: shown)
                }
            } else {
                Placeholder(scanning: store.isScanning || store.snapshot == nil, problem: store.problems["core"])
            }
            if !store.working.isEmpty {
                LiveRow(sessions: store.working).transition(.opacity.combined(with: .move(edge: .top)))
            }
            if prefs.showCoverage, let coverage = store.snapshot?.coverage {
                CoverageLine(coverage: coverage).reveal(5, shown: shown)
            }
            Footer(store: store, actions: actions, copyImage: copyImage).reveal(5, shown: shown)
        }
        .animation(.smooth(duration: 0.3), value: store.working.isEmpty)
        .environment(\.currency, prefs.display(fx: store.snapshot?.fx))
        .background {
            Button(L("Refresh"), action: actions.refresh).keyboardShortcut("r").opacity(0).allowsHitTesting(false)
        }
        .padding(Theme.padding)
        .frame(width: Theme.panelWidth)
        .foregroundStyle(Theme.ink)
        .task { shown = true }
    }
}

extension PanelView {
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

// MARK: Period picker

private struct PeriodPicker: View {
    @Binding var selection: String
    let ids: [String]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ids, id: \.self) { id in
                Button {
                    withAnimation(.spring(duration: 0.3)) { selection = id }
                } label: {
                    Text(periodName(id))
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .foregroundStyle(selection == id ? Theme.ink : Theme.secondary)
                        .background {
                            if selection == id {
                                Capsule().fill(Theme.chipFill).matchedGeometryEffect(id: "sel", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.tileFill))
        .overlay(Capsule().strokeBorder(Theme.tileStroke, lineWidth: 0.5))
    }
}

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

// MARK: Summary

private struct Summary: View {
    let period: Snapshot.Period
    let budget: Double
    let scanning: Bool
    let progress: Double
    @State private var shownCost = 0.0
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                CountingText(value: shownCost) { [currency] in "~" + Format.money($0, in: currency) }
                    .font(Theme.bigNumber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer()
                Chip(text: L("API equivalent"))
                    .help(L("Estimated from list prices, not a bill."))
            }
            HStack(spacing: 5) {
                Chip(text: L("\(Format.tokens(period.tokens.total)) tokens"))
                Chip(text: Format.duration(period.activeS, hour: L("h"), minute: L("m")))
                Chip(text: L("\(period.sessions) sessions"))
                if budget > 0 { budgetChip }
                Spacer(minLength: 0)
                if scanning {
                    Text(L("Scanning \(Int(progress * 100))%")).font(Theme.small).foregroundStyle(Theme.live)
                }
            }
        }
        .onAppear { animate(to: period.cost, duration: 0.8) }
        .onChange(of: period.cost) { _, cost in animate(to: cost, duration: 0.5) }
    }

    private var budgetChip: some View {
        let used = period.cost / budget
        let percent = Int((used * 100).rounded())
        let color: Color? = used >= 1 ? Theme.over : used >= 0.8 ? Theme.accent : nil
        return Chip(text: L("\(percent)% of budget"), color: color)
            .help(L("Limit \(Format.money(budget, in: currency))"))
    }

    private func animate(to cost: Double, duration: Double) {
        withAnimation(.easeOut(duration: duration)) { shownCost = cost }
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
        Tile(icon: "square.stack.3d.up.fill", title: L("Tools")) {
            VStack(spacing: 9) {
                ForEach(period.byProvider, id: \.id) { p in
                    VStack(alignment: .leading, spacing: 4) {
                        ProviderRow(total: p, expandable: expandable, open: open.contains(p.id))
                            .contentShape(Rectangle())
                            .onTapGesture { if expandable { toggle(p.id) } }
                        if expandable && open.contains(p.id) {
                            ProviderDetail(total: p, last30: last30?.byProvider.first { $0.id == p.id })
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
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

private struct ProviderRow: View {
    let total: Snapshot.ProviderTotal
    var expandable = false
    var open = false
    @State private var filled = false
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Circle().fill(Theme.providerColor(total.id)).frame(width: 7, height: 7)
                Text(verbatim: Theme.providerName(total.id)).font(Theme.row)
                if expandable {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.tertiary)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                Spacer(minLength: 4)
                Text(verbatim: costText).font(Theme.rowValue).contentTransition(.numericText())
                Text(verbatim: Format.tokens(total.tokens.total))
                    .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                    .frame(width: 46, alignment: .trailing)
                Text(verbatim: Format.duration(total.activeS, hour: L("h"), minute: L("m")))
                    .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                    .lineLimit(1).fixedSize()
                    .frame(minWidth: 58, alignment: .trailing)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule().fill(Theme.providerColor(total.id))
                        .frame(width: filled ? max(3, geo.size.width * total.share) : 3)
                }
            }
            .frame(height: 3)
        }
        .help(total.topModel.map { L("Top model: \($0)") } ?? "")
        .animation(.smooth(duration: 0.5), value: total.share)
        .task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.smooth(duration: 0.7)) { filled = true }
        }
    }

    private var costText: String {
        if total.cost == 0 && total.unpricedTokens > 0 { return L("no price") }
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
                Image(systemName: "creditcard.fill").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(L("Plans \(Format.money(paid, in: currency)) → \(Format.multiple(m)) value"))
                Spacer()
            }
            .font(Theme.caption)
            .padding(10)
            .tileBackground()
        }
    }
}
