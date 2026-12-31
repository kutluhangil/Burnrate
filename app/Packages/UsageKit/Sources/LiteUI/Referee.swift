import Foundation
import UsageCore

/// A day's best marks, kept because the logs' totals do not show them.
struct DayMarks: Codable, Equatable {
    struct Mark: Codable, Equatable { let tool: String; let value: Int64 }
    let day: String
    /// Most tokens in one blow.
    var hardest: Mark?
    /// Most blows without a break.
    var combo: Mark?
}

/// Watches the snapshots go by and says what happened between them.
struct Referee {
    enum Call: Equatable {
        case blow(String, Int64)
        /// The tool's 5-hour limit was all but gone and has started over.
        case rise(String)
        case lead(from: String, to: String)
        case news(Honours.News)
        /// The week's goal is reached.
        case bossDown
    }

    private struct Reading { let day: String; let at: Date; let tokens: [String: Int64] }
    private struct Streak { var count: Int; var at: Date }

    /// Tokens after a longer silence of the reader are a catch-up, not a blow.
    private static let longestGap = 90.0
    /// A tool quiet for longer has stopped; its combo is over.
    private static let comboGap = 60.0
    static let strain = LimitWarning.level

    /// Two weeks of days, for the ceremony and the week's card.
    private static let keptDays = 14
    /// The days' marks, oldest first.
    private(set) var marks: [DayMarks]
    private var last: Reading?
    private var strained: Set<String> = []
    private var streaks: [String: Streak] = [:]

    init(marks: [DayMarks] = []) { self.marks = marks }

    mutating func read(_ snapshot: Snapshot, working: Set<String>, calendar: Calendar = .current) -> [Call] {
        guard snapshot.scan.state == "ready" else { return [] }
        let at = snapshot.generatedAt, day = LiteBoard.key(at, calendar)
        let entries = snapshot.daily.last { $0.date == day }?.providers ?? [:]
        let now = Reading(day: day, at: at, tokens: entries.mapValues(\.tokens))
        defer { last = now }
        var calls = rises(snapshot)
        streaks = streaks.filter { working.contains($0.key) || at.timeIntervalSince($0.value.at) <= Self.comboGap }
        guard let last, last.day == day, at.timeIntervalSince(last.at) <= Self.longestGap else { return calls }
        for tool in LiteTools.providers {
            let tokens = (now.tokens[tool] ?? 0) - (last.tokens[tool] ?? 0)
            guard tokens > 0 else { continue }
            calls.append(.blow(tool, tokens))
            streaks[tool] = Streak(count: (streaks[tool]?.count ?? 0) + 1, at: at)
            note(day, tool, tokens)
        }
        if let from = Self.leader(last.tokens), let to = Self.leader(now.tokens), from != to { calls.append(.lead(from: from, to: to)) }
        return calls
    }

    /// Blows the tool has landed without a break.
    func combo(_ tool: String) -> Int { streaks[tool]?.count ?? 0 }

    func marks(on day: String) -> DayMarks? { marks.last { $0.day == day } }

    /// Forgets the last reading, before another set of logs is read.
    mutating func reset() {
        last = nil
        strained = []
        streaks = [:]
    }

    private mutating func note(_ day: String, _ tool: String, _ tokens: Int64) {
        var today = marks(on: day) ?? DayMarks(day: day)
        if tokens > today.hardest?.value ?? 0 { today.hardest = .init(tool: tool, value: tokens) }
        let combo = Int64(combo(tool))
        if combo > today.combo?.value ?? 0 { today.combo = .init(tool: tool, value: combo) }
        marks = (marks.filter { $0.day != day } + [today]).suffix(Self.keptDays)
    }

    private mutating func rises(_ snapshot: Snapshot) -> [Call] {
        let now = Set(LimitBoard.cards(limits: snapshot.measuredLimits, quota: nil).filter {
            $0.window == "session" && $0.source != .stale && !LiteBoard.ToolLimit.isRefuted($0) && $0.usedPercent >= Self.strain
        }.map(\.provider))
        defer { strained = now }
        return strained.subtracting(now).sorted().map(Call.rise)
    }

    private static func leader(_ tokens: [String: Int64]) -> String? {
        tokens.filter { $0.value > 0 }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }
}

/// What the arena shows when a day ends.
struct Ceremony: Equatable {
    let date: Date
    let winner: String
    let points: Int
    let marks: DayMarks?
    /// Who takes the week's belt; only when the day was a Sunday.
    let belt: String?

    /// Yesterday's, if someone won it.
    init?(_ standings: Standings, marks: (String) -> DayMarks?, calendar: Calendar = .current) {
        guard let day = standings.week.last, let winner = day.tool else { return nil }
        date = day.date
        self.winner = winner
        points = Int(day.tokens / Standings.point)
        self.marks = marks(LiteBoard.key(day.date, calendar))
        belt = calendar.component(.weekday, from: day.date) == 1 ? standings.belt : nil
    }
}
