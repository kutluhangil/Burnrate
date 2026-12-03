import Charts
import SwiftUI
import UsageCore

/// Actions the panel asks the app to perform.
public struct PanelActions {
    public var openSettings: () -> Void
    public var quit: () -> Void

    public init(openSettings: @escaping () -> Void, quit: @escaping () -> Void) {
        self.openSettings = openSettings
        self.quit = quit
    }
}

/// The drop-down panel: period picker, total, chart, providers, live sessions.
public struct PanelView: View {
    let store: UsageStore
    let prefs: Preferences
    let actions: PanelActions
    @State private var period: String

    public init(store: UsageStore, prefs: Preferences, actions: PanelActions) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        _period = State(initialValue: prefs.defaultPeriod)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            PeriodPicker(selection: $period)
            if let snapshot = store.snapshot, let p = snapshot.periods[period] {
                Summary(period: p, scanning: store.isScanning, progress: snapshot.scan.progress)
                UsageChart(bars: ChartSeries.bars(for: period, daily: snapshot.daily))
                ProviderList(period: p, sources: snapshot.coverage.sources, disabled: prefs.disabledProviders)
                if prefs.monthlySubscription > 0 {
                    ValueRow(apiCost: p.cost, paid: SubscriptionValue.fee(monthly: prefs.monthlySubscription,
                                                                          period: period, start: p.start))
                }
            } else {
                Placeholder(scanning: store.isScanning || store.snapshot == nil, problem: store.problems["core"])
            }
            if !store.working.isEmpty {
                LiveRow(sessions: store.working)
            }
            Footer(store: store, actions: actions)
        }
        .padding(Theme.padding)
        .frame(width: Theme.panelWidth)
        .foregroundStyle(Theme.ink)
    }
}

// MARK: Period picker

private struct PeriodPicker: View {
    @Binding var selection: String
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Snapshot.periodIDs, id: \.self) { id in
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
    }
}

func periodName(_ id: String) -> String {
    switch id {
    case "today": L("Today")
    case "week": L("Week")
    case "month": L("Month")
    case "year": L("Year")
    default: L("All")
    }
}

// MARK: Summary

private struct Summary: View {
    let period: Snapshot.Period
    let scanning: Bool
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "~" + Format.money(period.cost))
                    .font(Theme.bigNumber)
                    .contentTransition(.numericText())
                Spacer()
                Text(L("API equivalent"))
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiary)
                    .help(L("Estimated from list prices, not a bill."))
            }
            HStack(spacing: 6) {
                Text(L("\(Format.tokens(period.tokens.total)) tokens"))
                Text(verbatim: "·")
                Text(verbatim: Format.duration(period.activeS, hour: L("h"), minute: L("m")))
                Text(verbatim: "·")
                Text(L("\(period.sessions) sessions"))
                if scanning {
                    Spacer()
                    Text(L("Scanning \(Int(progress * 100))%")).foregroundStyle(Theme.live)
                }
            }
            .font(Theme.caption)
            .foregroundStyle(Theme.secondary)
        }
    }
}

// MARK: Chart

private struct UsageChart: View {
    let bars: [ChartBar]
    @State private var hovered: String?

    private var providers: [String] {
        Theme.providerIDs.filter { id in bars.contains { ($0.costs[id] ?? 0) > 0 } }
    }

    private var monthly: Bool { bars.first?.id.count == 7 }

    var body: some View {
        let hoveredBar = bars.first { $0.id == hovered }
        VStack(alignment: .leading, spacing: 4) {
            Chart {
                ForEach(bars) { bar in
                    ForEach(providers, id: \.self) { p in
                        BarMark(x: .value("Date", bar.id), y: .value("Cost", bar.costs[p] ?? 0), width: .ratio(0.7))
                            .foregroundStyle(Theme.providerColor(p))
                            .opacity(hovered == nil || hovered == bar.id ? 1 : 0.45)
                    }
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartOverlay { proxy in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point): hovered = proxy.value(atX: point.x, as: String.self)
                        case .ended: hovered = nil
                        }
                    }
            }
            .frame(height: 64)

            HStack {
                if let bar = hoveredBar {
                    Text(bar.date, format: monthly ? .dateTime.month(.wide).year()
                                                   : .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    Spacer()
                    Text(verbatim: "~" + Format.money(bar.cost) + " · " + Format.tokens(bar.tokenTotal))
                } else if let first = bars.first, let last = bars.last {
                    Text(first.date, format: axisFormat)
                    Spacer()
                    Text(last.date, format: axisFormat)
                }
            }
            .font(Theme.small)
            .foregroundStyle(Theme.tertiary)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous).fill(Theme.tileFill))
    }

    private var axisFormat: Date.FormatStyle {
        monthly ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.day().month(.abbreviated)
    }
}

// MARK: Providers

private struct ProviderList: View {
    let period: Snapshot.Period
    let sources: [String: String]
    let disabled: Set<String>

    private var missing: [String] {
        Theme.providerIDs.filter { id in
            !disabled.contains(id) && sources[id] != nil && sources[id] != "ok"
                && !period.byProvider.contains { $0.id == id }
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            ForEach(period.byProvider, id: \.id) { p in
                ProviderRow(total: p)
            }
            if period.byProvider.isEmpty {
                Text(L("No usage in this period."))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !missing.isEmpty {
                Text(L("Not found: \(missing.map(Theme.providerName).joined(separator: ", "))"))
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous).fill(Theme.tileFill))
    }
}

private struct ProviderRow: View {
    let total: Snapshot.ProviderTotal

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 8) {
                Circle().fill(Theme.providerColor(total.id)).frame(width: 7, height: 7)
                Text(verbatim: Theme.providerName(total.id)).font(Theme.row)
                Spacer(minLength: 4)
                Text(verbatim: costText).font(Theme.rowValue)
                Text(verbatim: Format.tokens(total.tokens.total))
                    .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                    .frame(width: 46, alignment: .trailing)
                Text(verbatim: Format.duration(total.activeS, hour: L("h"), minute: L("m")))
                    .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                    .frame(width: 58, alignment: .trailing)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule().fill(Theme.providerColor(total.id))
                        .frame(width: max(3, geo.size.width * total.share))
                }
            }
            .frame(height: 3)
        }
        .help(total.topModel.map { L("Top model: \($0)") } ?? "")
    }

    private var costText: String {
        if total.cost == 0 && total.unpricedTokens > 0 { return L("no price") }
        let base = "~" + Format.money(total.cost)
        return total.unpricedTokens > 0 ? base + "+" : base
    }
}

// MARK: Subscription value

private struct ValueRow: View {
    let apiCost: Double
    let paid: Double

    var body: some View {
        if let m = SubscriptionValue.multiple(apiCost: apiCost, paid: paid) {
            HStack(spacing: 6) {
                Image(systemName: "creditcard").foregroundStyle(Theme.secondary)
                Text(L("Plans \(Format.money(paid)) → \(Format.multiple(m)) value"))
                Spacer()
            }
            .font(Theme.caption)
            .padding(.horizontal, 4)
        }
    }
}

// MARK: Live sessions

private struct LiveRow: View {
    let sessions: [LiveSession]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 4) {
                ForEach(sessions.prefix(3)) { s in
                    HStack(spacing: 6) {
                        Circle().fill(Theme.providerColor(s.provider)).frame(width: 6, height: 6)
                        Text(L("Now")).foregroundStyle(Theme.secondary)
                        Text(verbatim: Theme.providerName(s.provider)).fontWeight(.semibold)
                        Text(verbatim: "·").foregroundStyle(Theme.tertiary)
                        Text(verbatim: s.project).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(verbatim: Format.duration(Int64(max(0, context.date.timeIntervalSince(s.startedAt))),
                                                       hour: L("h"), minute: L("m")))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }
            .font(Theme.caption)
            .padding(.horizontal, 4)
        }
    }
}

// MARK: Placeholder and footer

private struct Placeholder: View {
    let scanning: Bool
    let problem: String?

    var body: some View {
        VStack(spacing: 8) {
            if let problem, !scanning {
                Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(Theme.secondary)
                Text(verbatim: problem).font(Theme.caption).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView().controlSize(.small)
                Text(L("Reading your logs…")).font(Theme.caption).foregroundStyle(Theme.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }
}

private struct Footer: View {
    let store: UsageStore
    let actions: PanelActions

    var body: some View {
        VStack(spacing: 8) {
            if let models = store.snapshot?.coverage.unpricedModels, !models.isEmpty {
                Text(L("No price yet for \(models.joined(separator: ", ")); counted as tokens only."))
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider().overlay(Theme.track)
            HStack(spacing: 14) {
                if let last = store.lastUpdate {
                    TimelineView(.periodic(from: .now, by: 15)) { _ in
                        Label(last.formatted(.relative(presentation: .named)), systemImage: "arrow.clockwise")
                    }
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiary)
                }
                Spacer()
                Button(L("Settings"), action: actions.openSettings)
                Button(L("Quit"), action: actions.quit)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(Theme.secondary)
        }
    }
}
