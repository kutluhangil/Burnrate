import MacMonitor
import SwiftUI
import UsageCore

/// Costs for four periods, a half-year heat map, the alerts, the limits, then this Mac and Docker.
struct OverviewTab: View {
    let store: UsageStore
    let prefs: Preferences
    let mac: MacMonitor?
    let docker: DockerMonitor?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            if let snapshot = store.snapshot {
                HStack(spacing: Theme.gap) {
                    ForEach(["today", "week", "month", "all"], id: \.self) { id in
                        if let p = snapshot.periods[id] { CostTile(title: periodName(id), period: p) }
                    }
                }
                HStack(alignment: .top, spacing: Theme.gap) {
                    HeatmapTile(daily: snapshot.daily)
                    AlertsTile(alerts: alerts).frame(width: 300)
                }
                let cards = store.limitCards(network: prefs.showQuotas)
                if !cards.isEmpty { LimitsSection(cards: cards) }
            } else {
                Placeholder(scanning: true, problem: store.problems["core"])
            }
            HStack(alignment: .top, spacing: Theme.gap) {
                if let snapshot = mac?.snapshot {
                    MacSection(snapshot: snapshot, cpuHistory: mac?.cpuHistory ?? [], open: .constant(true))
                }
                if let report = docker?.report, report.state != "not_installed" {
                    DockerSection(report: report)
                }
            }
        }
    }

    private var alerts: [SystemAlert] {
        (mac?.snapshot.map(SystemAlerts.mac) ?? []) + (docker?.report.map(SystemAlerts.docker) ?? [])
    }
}

private struct CostTile: View {
    let title: String
    let period: Snapshot.Period
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DotLabel(text: title, trailing: Format.tokens(period.tokens.total))
            DotNumber(value: period.cost, format: { [currency] in Format.money($0, in: currency) }, dot: 4, maxWidth: 170)
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
    }
}

/// The last 26 weeks of spend, one square per day, darker orange for costlier days.
struct HeatmapTile: View {
    let daily: [Snapshot.Day]
    var now: Date = .now
    @Environment(\.currency) private var currency

    static let weeks = 26

    var body: some View {
        let days = Self.grid(daily: daily, now: now)
        let top = days.compactMap(\.cost).max() ?? 0
        Tile(icon: "square.grid.3x3.fill", title: L("Spend, last 26 weeks"), chip: summary(days)) {
            HStack(alignment: .top, spacing: 4) {
                ForEach(0..<Self.weeks, id: \.self) { week in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { weekday in
                            let day = days[week * 7 + weekday]
                            RoundedRectangle(cornerRadius: 2.5)
                                .fill(color(day.cost, top: top))
                                .aspectRatio(1, contentMode: .fit)
                                .frame(maxWidth: 24)
                                .help(day.cost.map { "\(day.label) · \(Format.money($0, in: currency))" } ?? day.label)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        }
    }

    private func color(_ cost: Double?, top: Double) -> Color {
        guard let cost else { return .clear }
        guard cost > 0, top > 0 else { return Color.white.opacity(0.08) }
        return Dot.orange.opacity(0.28 + 0.72 * pow(cost / top, 0.6))
    }

    private func summary(_ days: [Cell]) -> String {
        let active = days.filter { ($0.cost ?? 0) > 0 }.count
        return L("\(active) active days")
    }

    struct Cell {
        let label: String
        /// Nil for days after today.
        let cost: Double?
    }

    /// 26 columns of 7 days, oldest first, the last column holding this week.
    static func grid(daily: [Snapshot.Day], now: Date, calendar: Calendar = .current) -> [Cell] {
        var costs: [String: Double] = [:]
        for day in daily { costs[day.date] = day.providers.values.reduce(0) { $0 + $1.cost } }
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let first = calendar.date(byAdding: .day, value: -7 * (weeks - 1), to: weekStart) ?? weekStart
        let key = DateFormatter()
        key.locale = Locale(identifier: "en_US_POSIX")
        key.calendar = calendar
        key.timeZone = calendar.timeZone
        key.dateFormat = "yyyy-MM-dd"
        return (0..<(weeks * 7)).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: first) ?? first
            let label = date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            return Cell(label: label, cost: date > today ? nil : costs[key.string(from: date)] ?? 0)
        }
    }
}

struct AlertsTile: View {
    let alerts: [SystemAlert]

    var body: some View {
        Tile(icon: "bell", title: L("Alerts"), chip: alerts.isEmpty ? nil : String(alerts.count)) {
            if alerts.isEmpty {
                Text(L("All clear: CPU temperature, disk space, memory and containers are fine."))
                    .font(Theme.caption).foregroundStyle(Dot.ink2).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(alerts) { alert in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: Self.icon(alert.kind)).foregroundStyle(Theme.over).frame(width: 14)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: alert.title).font(Dot.row)
                                Text(verbatim: alert.body).font(Theme.caption).foregroundStyle(Dot.ink2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    static func icon(_ kind: SystemAlert.Kind) -> String {
        switch kind {
        case .hotCPU: "thermometer.high"
        case .lowDisk: "internaldrive"
        case .memory: "memorychip"
        case .container: "shippingbox"
        }
    }
}
