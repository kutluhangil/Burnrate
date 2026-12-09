import MacMonitor
import SwiftUI
import UsageCore

/// Four costs across the top; the half-year heat map beside this month's tools; this Mac four tiles
/// wide; the limits; then alerts and Docker side by side, ending level.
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
                    HeatmapTile(daily: snapshot.daily).frame(maxHeight: .infinity)
                    if let month = snapshot.periods["month"] {
                        MonthToolsTile(period: month).frame(width: 300)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Placeholder(scanning: true, problem: store.problems["core"])
            }
            LiveMacSection(mac: mac)
            let cards = store.limitCards(network: prefs.showQuotas)
            if !cards.isEmpty { LimitsSection(cards: cards, columns: Self.limitColumns(cards.count)) }
            LiveStatusRow(mac: mac, docker: docker)
        }
    }

    /// One row up to five limits, then rows of three or four.
    static func limitColumns(_ count: Int) -> Int {
        switch count {
        case ...5: max(count, 2)
        case 6, 9: 3
        default: 4
        }
    }
}

/// The parts that change with every Mac or Docker reading, kept in their own views so a new reading
/// redraws only them and not the costs, heat map and limits.
private struct LiveMacSection: View {
    let mac: MacMonitor?

    var body: some View {
        if let mac, let snapshot = mac.snapshot {
            MacSection(snapshot: snapshot, cpuHistory: mac.cpuHistory, gpuHistory: mac.gpuHistory,
                       open: .constant(true), columns: 4)
        }
    }
}

private struct LiveStatusRow: View {
    let mac: MacMonitor?
    let docker: DockerMonitor?

    var body: some View {
        HStack(alignment: .top, spacing: Theme.gap) {
            AlertsTile(alerts: (mac?.snapshot.map(SystemAlerts.mac) ?? []) + (docker?.report.map(SystemAlerts.docker) ?? []),
                       stretch: true)
            if let report = docker?.report, report.state != "not_installed" {
                DockerSection(report: report, stretch: true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// This month's spend split by tool, costliest first, with the month-end forecast.
private struct MonthToolsTile: View {
    let period: Snapshot.Period
    @Environment(\.currency) private var currency

    static let rows = 4
    static let projectRows = 5

    var body: some View {
        Tile(icon: "chart.bar.xaxis", title: L("This month by tool"), chip: L("\(period.sessions) sessions"), stretch: true) {
            if period.byProvider.isEmpty {
                Text(L("Nothing in this period.")).font(Theme.caption).foregroundStyle(Dot.ink2)
            } else {
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(period.byProvider.prefix(Self.rows), id: \.id) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Circle().fill(Theme.providerColor(row.id)).frame(width: 6, height: 6)
                                Text(verbatim: Theme.providerName(row.id)).font(Dot.row).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(verbatim: row.cost > 0 || row.unpricedTokens == 0 ? Format.money(row.cost, in: currency) : "—")
                                    .font(Dot.rowValue)
                                Text(verbatim: "\(Int((row.share * 100).rounded()))%")
                                    .font(Dot.small).foregroundStyle(Dot.ink2).frame(width: 34, alignment: .trailing)
                            }
                            ShareBar(percent: row.share * 100, color: Theme.providerColor(row.id))
                        }
                    }
                }
                .padding(.top, 2)
            }
            if !period.projects.isEmpty {
                Text(L("Top projects")).font(Dot.small).foregroundStyle(Dot.ink2).padding(.top, 10)
                VStack(spacing: 7) {
                    ForEach(period.projects.prefix(Self.projectRows), id: \.name) { project in
                        HStack(spacing: 6) {
                            HStack(spacing: 3) {
                                ForEach(project.providers, id: \.self) {
                                    Circle().fill(Theme.providerColor($0)).frame(width: 5, height: 5)
                                }
                            }
                            .frame(width: 18, alignment: .leading)
                            Text(verbatim: project.name).font(Dot.row).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 4)
                            Text(verbatim: project.cost > 0 || project.unpricedTokens == 0 ? Format.money(project.cost, in: currency) : "—")
                                .font(Dot.rowValue).foregroundStyle(Dot.ink2)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            if let forecast = period.forecast {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                    Text(L("On pace for \(Format.money(forecast, in: currency)) by month end")).lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(Dot.small)
                .foregroundStyle(Dot.ink2)
            }
        }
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
            Text(verbatim: L("\(period.sessions) sessions · \(Format.duration(period.activeS)) active"))
                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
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
        Tile(icon: "square.grid.3x3.fill", title: L("Spend, last 26 weeks"), chip: summary(days), stretch: true) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Color.clear.frame(width: Self.labelWidth, height: 12)
                    ForEach(0..<Self.weeks, id: \.self) { week in
                        Color.clear.frame(maxWidth: 24).frame(height: 12)
                            .overlay(alignment: .leading) {
                                if let month = Self.monthStart(days, week: week) {
                                    Text(verbatim: month).font(Self.axis).foregroundStyle(Dot.ink2).fixedSize()
                                }
                            }
                    }
                }
                ForEach(0..<7, id: \.self) { weekday in
                    HStack(spacing: 4) {
                        Text(verbatim: weekday % 2 == 0 ? Self.weekdayName(days[weekday].date) : "")
                            .font(Self.axis).foregroundStyle(Dot.ink2)
                            .frame(width: Self.labelWidth, alignment: .leading)
                        ForEach(0..<Self.weeks, id: \.self) { week in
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
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if let best = days.filter({ ($0.cost ?? 0) > 0 }).max(by: { ($0.cost ?? 0) < ($1.cost ?? 0) }), let cost = best.cost {
                    Text(L("Costliest day: \(best.label) · \(Format.money(cost, in: currency))")).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(L("Low"))
                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 2).fill(color(level, top: 1)).frame(width: 10, height: 10)
                }
                Text(L("High"))
            }
            .font(Self.axis)
            .foregroundStyle(Dot.ink2)
        }
    }

    private static let axis = Font.system(size: 10).monospacedDigit()
    private static let labelWidth: CGFloat = 28

    private static func weekdayName(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated))
    }

    /// The month's short name over the column holding its first day.
    static func monthStart(_ days: [Cell], week: Int, calendar: Calendar = .current) -> String? {
        let column = days[(week * 7)..<(week * 7 + 7)]
        guard let first = column.first(where: { calendar.component(.day, from: $0.date) == 1 }) ?? (week == 0 ? column.first : nil)
        else { return nil }
        return first.date.formatted(.dateTime.month(.abbreviated))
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
        let date: Date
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
            return Cell(date: date, label: label, cost: date > today ? nil : costs[key.string(from: date)] ?? 0)
        }
    }
}

struct AlertsTile: View {
    let alerts: [SystemAlert]
    var stretch = false

    var body: some View {
        Tile(icon: "bell", title: L("Alerts"), chip: alerts.isEmpty ? nil : String(alerts.count), stretch: stretch) {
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
