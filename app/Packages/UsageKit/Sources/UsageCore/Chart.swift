import Foundation

/// One bar of the panel chart: a day or a month, split by provider.
public struct ChartBar: Sendable, Equatable, Identifiable {
    public let id: String          // "2026-12-03" or "2026-12"
    public let label: String       // short axis label
    public let date: Date
    public let costs: [String: Double]
    public let tokens: [String: Int64]

    public var cost: Double { costs.values.reduce(0, +) }
    public var tokenTotal: Int64 { tokens.values.reduce(0, +) }
}

public enum ChartSeries {
    /// Bars for a period: daily for today (last 14 days), week and month; monthly for year and all.
    /// Days without usage are filled in so the axis has no gaps.
    public static func bars(for period: String, daily: [Snapshot.Day], now: Date = .now,
                            calendar: Calendar = .current) -> [ChartBar] {
        let today = calendar.startOfDay(for: now)
        switch period {
        case "year", "all":
            return monthly(daily, from: period == "year" ? calendar.date(from: calendar.dateComponents([.year], from: today)) : nil,
                           now: today, calendar: calendar)
        case "month":
            let start = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
            return days(daily, from: start, to: today, calendar: calendar)
        case "week":
            let back = (calendar.component(.weekday, from: today) + 5) % 7 // Monday = 0
            let start = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            return days(daily, from: start, to: today, calendar: calendar)
        case "last30":
            let start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
            return days(daily, from: start, to: today, calendar: calendar)
        default:
            let start = calendar.date(byAdding: .day, value: -13, to: today) ?? today
            return days(daily, from: start, to: today, calendar: calendar)
        }
    }

    private static func dayFormatter(_ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    private static func days(_ daily: [Snapshot.Day], from start: Date, to end: Date, calendar: Calendar) -> [ChartBar] {
        let f = dayFormatter(calendar)
        let byDate = Dictionary(daily.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [ChartBar] = []
        var d = start
        while d <= end {
            let key = f.string(from: d)
            let entry = byDate[key]
            out.append(ChartBar(id: key, label: String(calendar.component(.day, from: d)), date: d,
                                costs: entry?.providers.mapValues(\.cost) ?? [:],
                                tokens: entry?.providers.mapValues(\.tokens) ?? [:]))
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    private static func monthly(_ daily: [Snapshot.Day], from start: Date?, now: Date, calendar: Calendar) -> [ChartBar] {
        let f = dayFormatter(calendar)
        struct Bucket { var date: Date; var costs: [String: Double] = [:]; var tokens: [String: Int64] = [:] }
        var buckets: [String: Bucket] = [:]
        for day in daily {
            guard let date = f.date(from: day.date), start.map({ date >= $0 }) ?? true else { continue }
            let comps = calendar.dateComponents([.year, .month], from: date)
            guard let month = calendar.date(from: comps) else { continue }
            let key = String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
            var b = buckets[key] ?? Bucket(date: month)
            for (p, e) in day.providers {
                b.costs[p, default: 0] += e.cost
                b.tokens[p, default: 0] += e.tokens
            }
            buckets[key] = b
        }
        // Fill months between the first one with data (or January) and now.
        let first = start ?? buckets.values.map(\.date).min() ?? now
        var out: [ChartBar] = []
        var m = calendar.date(from: calendar.dateComponents([.year, .month], from: first)) ?? first
        let symbols = Calendar(identifier: .gregorian).shortStandaloneMonthSymbols
        while m <= now {
            let comps = calendar.dateComponents([.year, .month], from: m)
            let key = String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
            let b = buckets[key]
            let label = symbols[((comps.month ?? 1) - 1) % 12].prefix(1)
            out.append(ChartBar(id: key, label: String(label), date: m, costs: b?.costs ?? [:], tokens: b?.tokens ?? [:]))
            guard let next = calendar.date(byAdding: .month, value: 1, to: m) else { break }
            m = next
        }
        return out
    }
}

/// How much API value a flat subscription bought in a period.
public enum SubscriptionValue {
    /// The monthly fee scaled to the period's length so far (days elapsed / 30.44 days per month).
    public static func fee(monthly: Double, period: String, start: String?, now: Date = .now,
                           calendar: Calendar = .current) -> Double {
        fee(monthly: monthly, start: start, fallbackStart: nil, now: now, calendar: calendar)
    }

    /// Scales the monthly fee using `start`, falling back to `fallbackStart` (for `"all"`).
    public static func fee(monthly: Double, start: String?, fallbackStart: String?, now: Date = .now,
                           calendar: Calendar = .current) -> Double {
        guard monthly > 0 else { return 0 }
        let today = calendar.startOfDay(for: now)
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let from: Date
        if let chosen = start ?? fallbackStart, let d = f.date(from: chosen) {
            from = d
        } else {
            from = today
        }
        let days = Double((calendar.dateComponents([.day], from: from, to: today).day ?? 0) + 1)
        return monthly * days / 30.44
    }

    /// API value divided by what was paid; nil when nothing was paid.
    public static func multiple(apiCost: Double, paid: Double) -> Double? {
        paid > 0 ? apiCost / paid : nil
    }
}
