import SwiftUI
import UsageCore

// MARK: Spending

/// Today, the running window and 30 days, side by side.
struct ProviderTotals: View {
    let provider: String
    let snapshot: Snapshot
    let window: LimitCard?
    @Environment(\.currency) private var currency

    var body: some View {
        HStack(spacing: Dot.gap) {
            let today = snapshot.periods["today"]?.byProvider.first { $0.id == provider }
            let last30 = snapshot.periods[Snapshot.last30]?.byProvider.first { $0.id == provider }
            Total(label: L("Today"), cost: money(today?.cost ?? 0, today?.unpricedTokens ?? 0),
                  tokens: today?.tokens.total ?? 0)
            if let spend = window?.spend.first, let window {
                Total(label: LimitText.thisWindow(window), cost: money(spend.cost, spend.unpricedTokens), tokens: spend.tokens)
            } else {
                let week = snapshot.periods["week"]?.byProvider.first { $0.id == provider }
                Total(label: L("Week"), cost: money(week?.cost ?? 0, week?.unpricedTokens ?? 0), tokens: week?.tokens.total ?? 0)
            }
            Total(label: L("30 days"), cost: money(last30?.cost ?? 0, last30?.unpricedTokens ?? 0),
                  tokens: last30?.tokens.total ?? 0)
        }
    }

    private func money(_ cost: Double, _ unpriced: Int64) -> String {
        if cost == 0 && unpriced > 0 { return "—" }
        return "~" + Format.money(cost, in: currency) + (unpriced > 0 ? "+" : "")
    }
}

struct Total: View {
    let label: String
    let cost: String
    let tokens: Int64

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: label).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
            Text(verbatim: cost).font(.system(size: 15, weight: .medium).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText())
            Text(L("\(Format.tokens(tokens)) tokens")).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile(radius: 14)
        .accessibilityElement(children: .combine)
    }
}

/// The last 30 days of this tool's spend; hover a day for its cost.
struct ProviderSpend: View {
    let provider: String
    let daily: [Snapshot.Day]
    let now: Date
    @State private var hovered: Int?
    @Environment(\.currency) private var currency

    var body: some View {
        let days = Self.days(provider: provider, daily: daily, now: now)
        let peak = days.map(\.cost).max() ?? 0
        Tile(title: L("Last 30 days"), chip: peak > 0 ? L("peak \(Format.money(peak, in: currency))") : nil) {
            VStack(alignment: .leading, spacing: 6) {
                DrawIn { StepBars(values: days.map(\.cost), height: 40, lit: hovered, progress: $0) }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let p):
                            let width = Theme.panelWidth - 2 * (Theme.padding + Dot.padding)
                            hovered = min(days.count - 1, max(0, Int(p.x / (width / CGFloat(days.count)))))
                        case .ended: hovered = nil
                        }
                    }
                HStack {
                    if let i = hovered, days.indices.contains(i) {
                        Text(days[i].date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        Spacer()
                        Text(verbatim: "~" + Format.money(days[i].cost, in: currency) + " · " + Format.tokens(days[i].tokens))
                    } else if let first = days.first {
                        Text(first.date, format: .dateTime.day().month(.abbreviated))
                        Spacer()
                        Text(L("Today"))
                    }
                }
                .font(Dot.small)
                .foregroundStyle(Dot.ink2)
            }
        }
    }

    struct Day {
        let date: Date
        let cost: Double
        let tokens: Int64
    }

    /// One entry per calendar day, oldest first, ending today; days without use are zero.
    static func days(provider: String, daily: [Snapshot.Day], now: Date, count: Int = 30) -> [Day] {
        let byDate = Dictionary(daily.map { ($0.date, $0.providers[provider]) }, uniquingKeysWith: { a, _ in a })
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        return (0..<count).reversed().compactMap { back in
            guard let date = cal.date(byAdding: .day, value: -back, to: today) else { return nil }
            let c = cal.dateComponents([.year, .month, .day], from: date)
            let key = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
            let e = byDate[key] ?? nil
            return Day(date: date, cost: e?.cost ?? 0, tokens: e?.tokens ?? 0)
        }
    }
}

/// The running window and the ones before it, each with its dates, a bar against the costliest
/// and its cost, plus where the running one is heading at this pace.
struct WindowHistory: View {
    let card: LimitCard
    let now: Date
    @Environment(\.currency) private var currency

    var body: some View {
        let top = max(card.spend.map(\.cost).max() ?? 0, 0.0001)
        Tile(icon: "clock.arrow.circlepath", title: L("Recent windows"), chip: LimitText.windowName(card)) {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(card.spend.enumerated()), id: \.offset) { i, s in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(verbatim: Self.name(i)).font(Dot.row).foregroundStyle(i == 0 ? Dot.ink : Dot.unit)
                            Spacer(minLength: 4)
                            Text(verbatim: cost(s)).font(Dot.rowValue)
                            Text(verbatim: Format.tokens(s.tokens)).font(Dot.small).foregroundStyle(Dot.ink2)
                                .frame(minWidth: 38, alignment: .trailing)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Dot.ink.opacity(0.1))
                                Capsule().fill(i == 0 ? Theme.providerColor(card.provider) : Dot.ink.opacity(0.55))
                                    .frame(width: max(geo.size.width * CGFloat(s.cost / top), s.cost > 0 ? 3 : 0))
                            }
                        }
                        .frame(height: 3)
                        Text(verbatim: Self.range(s, now: now)).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
                    }
                }
                if let projected = projected {
                    Text(L("At this pace ~\(Format.money(projected, in: currency)) by the reset"))
                        .font(Dot.small).foregroundStyle(Dot.unit)
                }
                Text(L("From this Mac's logs at API rates."))
                    .font(Dot.small).foregroundStyle(Dot.ink2)
            }
        }
    }

    /// The running window's cost carried to its reset; nil until a tenth of it has passed.
    private var projected: Double? {
        guard let first = card.spend.first, first.cost > 0 else { return nil }
        let total = first.end.timeIntervalSince(first.start)
        let gone = now.timeIntervalSince(first.start)
        guard total > 0, gone / total >= 0.1, gone < total else { return nil }
        return first.cost * total / gone
    }

    private func cost(_ s: Snapshot.WindowSpend) -> String {
        if s.cost == 0 && s.unpricedTokens > 0 { return "—" }
        return "~" + Format.money(s.cost, in: currency) + (s.unpricedTokens > 0 ? "+" : "")
    }

    static func name(_ i: Int) -> String {
        switch i {
        case 0: L("This window")
        case 1: L("Last window")
        default: L("\(String(i)) windows ago")
        }
    }

    static func range(_ s: Snapshot.WindowSpend, now: Date) -> String {
        func text(_ d: Date) -> String {
            d.formatted(.dateTime.day().month(.abbreviated)) + " " + d.formatted(date: .omitted, time: .shortened)
        }
        return text(s.start) + " → " + text(s.end)
    }
}

/// This tool's latest sessions.
struct ProviderSessions: View {
    let sessions: [Snapshot.RecentSession]
    let now: Date
    @Environment(\.currency) private var currency

    var body: some View {
        Tile(icon: "list.bullet", title: L("Recent sessions")) {
            VStack(spacing: 8) {
                ForEach(sessions) { s in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: s.project ?? "—").font(Dot.row).lineLimit(1).truncationMode(.middle)
                            Text(verbatim: [s.model, s.lastAt.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(verbatim: s.cost == 0 && s.unpricedTokens > 0 ? "—" : "~" + Format.money(s.cost, in: currency))
                                .font(Dot.rowValue)
                            Text(verbatim: Format.tokens(s.tokens)).font(Dot.small).foregroundStyle(Dot.ink2)
                        }
                    }
                }
            }
        }
    }
}
