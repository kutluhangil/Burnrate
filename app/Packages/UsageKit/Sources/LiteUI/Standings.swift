import Foundation
import UsageCore

/// The score as the logs have it: 100K tokens are a point, and the tool with the most of them wins
/// the day. Everything comes from the days' totals, so it is the same after a restart.
struct Standings: Equatable {
    static let point: Int64 = 100_000
    /// The arena always has three corners; a tool never used sleeps in its own.
    static let corners = ["claude", "codex", "antigravity"]
    /// The second is this near the first when the last round is close.
    private static let closeShare = 0.85

    let fighters: [String]
    /// Points today, or days won in a longer period.
    let points: [Int]
    /// The tool with the most tokens today.
    let leader: String?
    /// Winners of the last seven full days, oldest first; nil for a day without use.
    let week: [Winner]
    /// Yesterday's winner wears the crown.
    var champion: String? { week.last?.tool }
    /// The winner of the last full week (Monday to Sunday) wears the belt.
    let belt: String?
    let isClose: Bool

    /// A day's winner and its tokens; no tool for a day without use.
    struct Winner: Equatable {
        let date: Date
        let tool: String?
        let tokens: Int64

        init(date: Date, entries: [String: Snapshot.DayEntry]) {
            let best = Standings.winner(entries)
            (self.date, tool, tokens) = (date, best?.key, best?.value.tokens ?? 0)
        }
    }

    init(snapshot: Snapshot?, fighters: [String], period: String = "today", at now: Date, calendar: Calendar = .current) {
        self.fighters = fighters
        let days = Dictionary((snapshot?.daily ?? []).map { ($0.date, $0.providers) }, uniquingKeysWith: { a, _ in a })
        let today = calendar.startOfDay(for: now), todayKey = LiteBoard.key(today, calendar)
        let entries = days[todayKey] ?? [:]
        let used = fighters.map { entries[$0]?.tokens ?? 0 }
        leader = Self.winner(entries)?.key
        let ranked = used.sorted(by: >)
        isClose = ranked.count > 1 && ranked[1] > 0 && Double(ranked[1]) >= Double(ranked[0]) * Self.closeShare
        if period == "today" {
            points = used.map { Int($0 / Self.point) }
        } else {
            let start = snapshot?.periods[period]?.start ?? ""
            let winners = days.filter { $0.key >= start && $0.key < todayKey }.compactMap { Self.winner($0.value)?.key }
            points = fighters.map { tool in winners.count { $0 == tool } }
        }
        func day(_ back: Int) -> Winner {
            let date = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            return Winner(date: date, entries: days[LiteBoard.key(date, calendar)] ?? [:])
        }
        week = (1...7).reversed().map(day)
        let sinceMonday = (calendar.component(.weekday, from: today) + 5) % 7
        belt = Self.ranking((1...7).map { day(sinceMonday + $0) }).first
    }

    /// A score read earlier, for the widget.
    init(fighters: [String], points: [Int], leader: String?) {
        (self.fighters, self.points, self.leader) = (fighters, points, leader)
        (week, belt, isClose) = ([], nil, false)
    }

    /// The tools for the arena's corners: those with a limit or at work, filled up to three.
    static func cast(_ shown: [String]) -> [String] {
        let missing = corners.filter { !shown.contains($0) }
        let all = shown + missing.prefix(max(corners.count - shown.count, 0))
        return LiteTools.providers.filter(all.contains)
    }

    private static func winner(_ entries: [String: Snapshot.DayEntry]) -> (key: String, value: Snapshot.DayEntry)? {
        entries.filter { $0.value.tokens > 0 }.max { ($0.value.tokens, $1.key) < ($1.value.tokens, $0.key) }
    }

    /// The tools that won a day, the one with the most days first; between equals, the more tokens on them.
    static func ranking(_ days: [Winner]) -> [String] {
        Dictionary(grouping: days.filter { $0.tool != nil }, by: { $0.tool ?? "" })
            .mapValues { (days: $0.count, tokens: $0.reduce(0) { $0 + $1.tokens }) }
            .sorted { ($0.value.days, $0.value.tokens, $1.key) > ($1.value.days, $1.value.tokens, $0.key) }.map(\.key)
    }
}
