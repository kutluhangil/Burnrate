import Foundation
import UsageCore

/// A week of the token fight, Monday to Sunday, from the days' totals.
struct WeekReport: Equatable {
    /// What a tool did in the week.
    struct Side: Equatable {
        let tool: String
        /// Days won.
        let days: Int
        let tokens: Int64
        let cost: Double
    }

    let monday: Date
    let sunday: Date
    /// Whether the week is still going on.
    let isOpen: Bool
    /// The tools used, the week's winner first.
    let sides: [Side]
    /// Monday first; days to come have no winner.
    let days: [Standings.Winner]
    /// The hardest blow, as far as the app saw it.
    let hardest: DayMarks.Mark?
    let boss: WeekBoss

    var winner: Side? { sides.first }
    var tokens: Int64 { sides.reduce(0) { $0 + $1.tokens } }
    var cost: Double { sides.reduce(0) { $0 + $1.cost } }

    /// The week `back` weeks ago; nil when nothing was used in it.
    init?(snapshot: Snapshot?, back: Int = 0, marks: (String) -> DayMarks?, at now: Date, calendar: Calendar = .current) {
        guard let snapshot, let first = calendar.date(byAdding: .day, value: -7 * back, to: calendar.monday(of: now)) else { return nil }
        let entries = Dictionary(snapshot.daily.map { ($0.date, $0.providers) }, uniquingKeysWith: { a, _ in a })
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
        let used = dates.map { entries[LiteBoard.key($0, calendar)] ?? [:] }
        let winners = zip(dates, used).map { Standings.Winner(date: $0, entries: $1) }, ranks = Standings.ranking(winners)
        sides = LiteTools.providers.compactMap { tool in
            let own = used.compactMap { $0[tool] }
            let tokens = own.reduce(0) { $0 + $1.tokens }
            guard tokens > 0 else { return nil }
            return Side(tool: tool, days: winners.count { $0.tool == tool }, tokens: tokens, cost: own.reduce(0) { $0 + $1.cost })
        }.sorted { (ranks.firstIndex(of: $0.tool) ?? .max, $1.tokens) < (ranks.firstIndex(of: $1.tool) ?? .max, $0.tokens) }
        guard !sides.isEmpty else { return nil }
        hardest = dates.compactMap { marks(LiteBoard.key($0, calendar))?.hardest }.max { $0.value < $1.value }
        monday = first
        sunday = dates.last ?? first
        days = winners
        boss = WeekBoss(snapshot: snapshot, at: first, calendar: calendar)
        isOpen = back == 0
    }
}

extension Calendar {
    /// The start of the week's Monday, whatever day the calendar's own weeks begin with.
    func monday(of date: Date) -> Date {
        let day = startOfDay(for: date)
        return self.date(byAdding: .day, value: -((component(.weekday, from: day) + 5) % 7), to: day) ?? day
    }
}
