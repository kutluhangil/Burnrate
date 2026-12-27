import Foundation
import UsageCore

/// What the numbers count.
public enum Measure: String, CaseIterable, Sendable {
    case cost, tokens
}

/// The snapshot arranged for the panel. Plain values, so it is tested without a view.
struct LiteBoard: Equatable {
    struct Slot: Equatable, Identifiable {
        let start: Date
        let hour: Int
        let value: Double
        let weather: UsageWeather
        let isNow: Bool
        var id: Date { start }
    }

    struct DayRow: Equatable, Identifiable {
        let date: Date
        let value: Double
        let activeS: Int64
        let weather: UsageWeather
        /// Value by tool, in the tools' order; only tools with some.
        let parts: [(id: String, value: Double)]
        let isToday: Bool
        var id: Date { date }

        static func == (a: DayRow, b: DayRow) -> Bool {
            a.date == b.date && a.value == b.value && a.activeS == b.activeS && a.weather == b.weather
                && a.isToday == b.isToday && a.parts.map(\.id) == b.parts.map(\.id) && a.parts.map(\.value) == b.parts.map(\.value)
        }
    }

    static let slotCount = 6
    static let barDots = 21

    /// The last six clock hours, the running one last.
    let slots: [Slot]
    /// The last 24 hours as shares of the busiest one.
    let skyline: [Double]
    /// Today first.
    let days: [DayRow]
    /// The end of the week's shared scale.
    let scaleMax: Double
    /// Tools with usage in the week.
    let tools: [String]
    /// The fullest limits the logs hold, at most three.
    let limits: [LimitCard]
    /// This hour beside the usual one.
    var now: UsageWeather { slots.last?.weather ?? .clear }

    init(snapshot: Snapshot?, measure: Measure, at date: Date, calendar: Calendar = .current) {
        let hourly = snapshot?.hourly
        let thisHour = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        let values = Dictionary((hourly?.hours ?? []).map { ($0.start, measure == .cost ? $0.cost : Double($0.tokens)) },
                                uniquingKeysWith: +)
        let typicalHour = measure == .cost ? hourly?.typicalCost ?? 0 : Double(hourly?.typicalTokens ?? 0)
        let hours = (0..<24).reversed().map { thisHour.addingTimeInterval(-Double($0) * 3600) }
        let peak = hours.map { values[$0] ?? 0 }.max() ?? 0
        skyline = peak > 0 ? hours.map { (values[$0] ?? 0) / peak } : []
        slots = hours.suffix(Self.slotCount).map { start in
            let value = values[start] ?? 0, isNow = start == thisHour
            // The running hour is judged by the part of it that has passed.
            let passed = isNow ? max(date.timeIntervalSince(start) / 3600, 0.25) : 1
            return Slot(start: start, hour: calendar.component(.hour, from: start), value: value,
                        weather: UsageWeather(value: value, typical: typicalHour * passed), isNow: isNow)
        }

        let byDate = Dictionary((snapshot?.daily ?? []).map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        func worth(_ e: Snapshot.DayEntry) -> Double { measure == .cost ? e.cost : Double(e.tokens) }
        let recent = (snapshot?.daily ?? []).suffix(35).map { $0.providers.values.map(worth).reduce(0, +) }.filter { $0 > 0 }.sorted()
        let typicalDay = recent.isEmpty ? 0 : recent[(recent.count - 1) / 2]
        let today = calendar.startOfDay(for: date)
        days = (0..<7).compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let found = byDate[Self.key(day, calendar)]
            let entries = found?.providers ?? [:]
            let parts = LiteTools.providers.compactMap { id in entries[id].map { (id: id, value: worth($0)) } }.filter { $0.value > 0 }
            let value = parts.map(\.value).reduce(0, +)
            return DayRow(date: day, value: value, activeS: found?.activeS ?? 0,
                          weather: UsageWeather(value: value, typical: typicalDay), parts: parts, isToday: back == 0)
        }
        scaleMax = Self.niceCeiling(days.map(\.value).max() ?? 0)
        let used = Set(days.flatMap { $0.parts.map(\.id) })
        tools = LiteTools.providers.filter(used.contains)
        limits = Array(LimitBoard.cards(limits: snapshot?.measuredLimits ?? [], quota: nil).filter(\.isReading)
            .sorted { $0.usedPercent > $1.usedPercent }.prefix(3))
    }

    /// The core's day key, "2026-12-27", in the calendar's time zone.
    static func key(_ day: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The next 1, 2, 4, 6 or 8 times a power of ten: an even number, so the middle label is short too.
    static func niceCeiling(_ v: Double) -> Double {
        guard v > 0 else { return 1 }
        let unit = pow(10, floor(log10(v)))
        return ([1, 2, 4, 6, 8].first { v <= $0 * unit } ?? 10) * unit
    }

    /// Lit dots per tool on the week's scale: the row's length is the day's total, at least one dot,
    /// and the tools split it by their share (largest remainders).
    static func dots(_ row: DayRow, scaleMax: Double, count: Int = barDots) -> [(id: String, dots: Int)] {
        guard row.value > 0, scaleMax > 0 else { return [] }
        let lit = min(max(Int((row.value / scaleMax * Double(count)).rounded()), 1), count)
        let exact = row.parts.map { $0.value / row.value * Double(lit) }
        var whole = exact.map { Int($0) }
        let order = exact.indices.sorted { exact[$0] - Double(whole[$0]) > exact[$1] - Double(whole[$1]) }
        for i in order.prefix(lit - whole.reduce(0, +)) { whole[i] += 1 }
        return zip(row.parts, whole).map { (id: $0.id, dots: $1) }.filter { $0.dots > 0 }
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
