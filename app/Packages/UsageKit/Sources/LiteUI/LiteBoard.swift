import Foundation
import UsageCore

/// What the numbers count.
public enum Measure: String, CaseIterable, Sendable {
    case cost, tokens
}

/// The snapshot arranged for the panel. Plain values, so it is tested without a view.
struct LiteBoard: Equatable {
    struct Part: Equatable { let id: String; let value: Double }

    struct DayBar: Equatable, Identifiable {
        let date: Date
        /// Value by tool, in the tools' order; only tools with some.
        let parts: [Part]
        var id: Date { date }
        var value: Double { parts.reduce(0) { $0 + $1.value } }
    }

    /// One tool's subscription limits.
    struct ToolLimit: Equatable, Identifiable {
        let id: String
        /// Shortest window first; empty without a reading or an estimate.
        let windows: [LimitCard]
        /// The fullest window, which decides when the tool stops.
        var tightest: LimitCard? { windows.filter { !Self.isRefuted($0) }.max { $0.usedPercent < $1.usedPercent } }
        var isEstimate: Bool { windows.contains { $0.source == .estimate } }
        /// No tool lets a limit be passed, so an estimate over 100 % has the ceiling wrong and says
        /// nothing about what is left.
        static func isRefuted(_ card: LimitCard) -> Bool { card.source == .estimate && card.usedPercent > 100 }
        /// Antigravity only logs a limit once it is hit, so silence means none was.
        var isClear: Bool { windows.isEmpty && id == "antigravity" }
        var canEstimate: Bool { windows.isEmpty && PlanCatalog.tiers.contains { $0.provider == id } }
    }

    static let shortSpan = 14
    static let longSpan = 42
    static let mostLimits = 3

    /// The spending chart's days, oldest first, today last.
    let days: [DayBar]
    /// How busy each hour of the last 24, or each day of a longer period, was: 0–3.
    let activity: [Int]
    /// The tools used lately, or with a reading.
    let limits: [ToolLimit]
    /// The period's tools, largest first.
    let tools: [Snapshot.ProviderTotal]
    /// Models of the period without a price.
    let unpriced: [String]

    init(snapshot: Snapshot?, measure: Measure, period: String = "today", at date: Date, calendar: Calendar = .current) {
        let daily = snapshot?.daily ?? []
        let byDate = Dictionary(daily.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        func worth(_ e: Snapshot.DayEntry) -> Double { measure == .cost ? e.cost : Double(e.tokens) }
        let today = calendar.startOfDay(for: date)
        let isShort = period == "today" || period == "week"
        days = (0..<(isShort ? Self.shortSpan : Self.longSpan)).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let entries = byDate[Self.key(day, calendar)]?.providers ?? [:]
            return DayBar(date: day, parts: LiteTools.providers.compactMap { id in
                entries[id].map { Part(id: id, value: worth($0)) }
            }.filter { $0.value > 0 })
        }

        if period == "today" {
            let thisHour = calendar.dateInterval(of: .hour, for: date)?.start ?? date
            let tokens = Dictionary((snapshot?.hourly?.hours ?? []).map { ($0.start, Double($0.tokens)) }, uniquingKeysWith: +)
            activity = Self.levels((0..<24).reversed().map { tokens[thisHour.addingTimeInterval(-Double($0) * 3600)] ?? 0 })
        } else {
            activity = Self.levels((0..<24).reversed().map { back in
                calendar.date(byAdding: .day, value: -back, to: today)
                    .flatMap { byDate[Self.key($0, calendar)] }?.providers.values.reduce(0) { $0 + Double($1.tokens) } ?? 0
            })
        }

        let cards = Dictionary(grouping: LimitBoard.cards(limits: snapshot?.measuredLimits ?? [], quota: nil)
            .filter { $0.source != .stale }, by: \.provider)
        let lately = Set(daily.suffix(35).flatMap { $0.providers.keys })
        limits = Array(LiteTools.providers.filter { lately.contains($0) || cards[$0] != nil }.prefix(Self.mostLimits).map {
            ToolLimit(id: $0, windows: (cards[$0] ?? []).sorted { ($0.minutes ?? .max) < ($1.minutes ?? .max) })
        })
        let totals = snapshot?.periods[period]?.byProvider ?? []
        tools = totals.filter { $0.tokens.total > 0 }.sorted { ($0.cost, $0.tokens.total) > ($1.cost, $1.tokens.total) }
        unpriced = tools.contains { $0.unpricedTokens > 0 } ? snapshot?.coverage.unpricedModels ?? [] : []
    }

    /// The core's day key, "2026-12-27", in the calendar's time zone.
    static func key(_ day: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Each value as 0…3 lit dots beside the largest; some use is never an unlit column.
    static func levels(_ values: [Double]) -> [Int] {
        let top = values.max() ?? 0
        return values.map { $0 > 0 ? max(1, Int((3 * $0 / top).rounded(.up))) : 0 }
    }

    /// Lit dots per tool in a day's column: its height is the day's total beside the peak, at least
    /// one dot, and the tools split it by their share (largest remainders).
    static func dots(_ day: DayBar, peak: Double, rows: Int) -> [(id: String, dots: Int)] {
        guard day.value > 0, peak > 0 else { return [] }
        let lit = min(max(Int((day.value / peak * Double(rows)).rounded()), 1), rows)
        let exact = day.parts.map { $0.value / day.value * Double(lit) }
        var whole = exact.map { Int($0) }
        let order = exact.indices.sorted { exact[$0] - Double(whole[$0]) > exact[$1] - Double(whole[$1]) }
        for i in order.prefix(lit - whole.reduce(0, +)) { whole[i] += 1 }
        return zip(day.parts, whole).map { (id: $0.id, dots: $1) }.filter { $0.dots > 0 }
    }

    /// `dots` split by share; every tool keeps one.
    static func share(_ parts: [(id: String, value: Double)], dots: Int) -> [(id: String, dots: Int)] {
        let total = parts.reduce(0) { $0 + $1.value }
        guard total > 0 else { return [] }
        var out = parts.map { (id: $0.id, dots: max(1, Int(($0.value / total * Double(dots)).rounded()))) }
        if let widest = out.indices.max(by: { out[$0].dots < out[$1].dots }) { out[widest].dots += dots - out.reduce(0) { $0 + $1.dots } }
        return out
    }
}

/// Numbers short enough for the dot font: "$6.1", "$184", "8.2M".
enum ShortNumber {
    static func text(_ value: Double, measure: Measure, currency: CurrencyDisplay, locale: Locale = .current) -> String {
        if measure == .tokens { return trim(value, locale) }
        return currency.symbol + trim(value * currency.rate, locale)
    }

    private static func trim(_ v: Double, _ locale: Locale) -> String {
        let (scaled, suffix): (Double, String) = switch v {
        case 999_500_000...: (v / 1e9, "B")
        case 999_500...: (v / 1e6, "M")
        case 999.5...: (v / 1e3, "K")
        default: (v, "")
        }
        let digits = scaled == 0 || scaled >= 9.95 ? 0 : 1
        return scaled.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never).locale(locale)) + suffix
    }
}
