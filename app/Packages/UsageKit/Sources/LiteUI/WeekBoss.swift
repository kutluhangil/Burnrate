import Foundation
import UsageCore

/// The week's giant. All tools fight it together: its health is the week's goal in tokens, and
/// every token used takes a little of it.
struct WeekBoss: Equatable {
    enum Kind: Int, CaseIterable {
        case golem, giant, robot

        var title: String {
            switch self {
            case .golem: L("Magma Golem")
            case .giant: L("Frost Giant")
            case .robot: L("Iron Titan")
            }
        }
    }

    /// The day of the week's Monday, "2026-12-28".
    let week: String
    let kind: Kind
    let goal: Int64
    let dealt: Int64

    var health: Double { max(0, 1 - Double(dealt) / Double(goal)) }
    var isBeaten: Bool { dealt >= goal }
    /// What is left of it; never 0 while it stands.
    var percent: Int { Int((health * 100).rounded(.up)) }

    private static let weeksBefore = 8
    private static let weeksCounted = 4
    private static let least: Int64 = 20_000_000
    private static let first: Int64 = 50_000_000

    init(week: String, kind: Kind, goal: Int64, dealt: Int64) {
        (self.week, self.kind, self.goal, self.dealt) = (week, kind, goal, dealt)
    }

    /// The boss of the week `now` is in. Its goal is what the last four weeks with use came to on average.
    init(snapshot: Snapshot, at now: Date, calendar: Calendar = .current) {
        let monday = calendar.monday(of: now)
        let days = Dictionary(snapshot.daily.map { ($0.date, $0.providers.values.reduce(0) { $0 + $1.tokens }) }, uniquingKeysWith: +)
        func tokens(_ back: Int) -> Int64 {
            (0..<7).reduce(0) { sum, day in
                let date = calendar.date(byAdding: .day, value: day - 7 * back, to: monday)
                return sum + (date.flatMap { days[LiteBoard.key($0, calendar)] } ?? 0)
            }
        }
        let used = (1...Self.weeksBefore).map(tokens).filter { $0 > 0 }.prefix(Self.weeksCounted)
        let ordinal = (calendar.ordinality(of: .day, in: .era, for: monday) ?? 0) / 7
        self.init(week: LiteBoard.key(monday, calendar), kind: Kind.allCases[ordinal % Kind.allCases.count],
                  goal: used.isEmpty ? Self.first : max(used.reduce(0, +) / Int64(used.count), Self.least), dealt: tokens(0))
    }
}
