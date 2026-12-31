import Foundation
import UsageCore

/// A tool's level: the square root of all its tokens, so each one takes longer than the last.
enum Level {
    static let highest = 99
    private static let step = 2_000_000.0

    static func of(_ tokens: Int64) -> Int { min(Int((Double(max(tokens, 0)) / step).squareRoot()) + 1, highest) }

    /// The tokens a level starts at.
    static func tokens(for level: Int) -> Int64 { Int64(pow(Double(level - 1), 2) * step) }

    /// How far the way to the next one has come, 0…1.
    static func progress(_ tokens: Int64) -> Double {
        let level = of(tokens)
        guard level < highest else { return 1 }
        let from = self.tokens(for: level), to = self.tokens(for: level + 1)
        return Double(tokens - from) / Double(to - from)
    }
}

/// The belt that goes with a level, as in a martial art.
enum Rank: Int, CaseIterable {
    case yellow = 5, orange = 10, green = 15, blue = 20, purple = 30, brown = 40, black = 50

    static func of(_ level: Int) -> Rank? { allCases.last { $0.rawValue <= level } }

    var color: UInt32 {
        switch self {
        case .yellow: 0xE8CC4A
        case .orange: 0xF07F2E
        case .green: 0x4FA85C
        case .blue: 0x3F78D8
        case .purple: 0x9058D0
        case .brown: 0x8A5636
        case .black: 0x141416
        }
    }

    var title: String {
        switch self {
        case .yellow: L("Yellow belt")
        case .orange: L("Orange belt")
        case .green: L("Green belt")
        case .blue: L("Blue belt")
        case .purple: L("Purple belt")
        case .brown: L("Brown belt")
        case .black: L("Black belt")
        }
    }
}

/// What a character may wear, from the level that opens it.
public enum Coat: String, CaseIterable, Sendable, Codable {
    case own, silver, gold, prism

    var level: Int {
        switch self {
        case .own: 1
        case .silver: 10
        case .gold: 25
        case .prism: 50
        }
    }

    var title: String {
        switch self {
        case .own: L("Own colour")
        case .silver: L("Silver")
        case .gold: L("Gold")
        case .prism: L("Prism")
        }
    }

    /// The coat's colour and shade; the prism's change with the tick, and its own has none.
    func dye(_ tick: Int = 0) -> (color: UInt32, shade: UInt32)? {
        switch self {
        case .own: nil
        case .silver: (0xD3DAE2, 0x8C97A4)
        case .gold: (0xF0C04C, 0xA87A26)
        case .prism:
            (Self.hue(Double(wrap(tick, 96)) / 96, light: 1), Self.hue(Double(wrap(tick, 96)) / 96, light: 0.62))
        }
    }

    private static func hue(_ turn: Double, light: Double) -> UInt32 {
        func channel(_ shift: Double) -> UInt32 {
            let wave = 0.5 + 0.5 * cos(2 * .pi * (turn - shift))
            return UInt32((0.4 + 0.58 * wave) * light * 255)
        }
        return channel(0) << 16 | channel(1 / 3) << 8 | channel(2 / 3)
    }
}

enum Badge: String, CaseIterable, Codable {
    case firstWin, warmUp, wildfire, billion, week, month, hatTrick, fullHouse, heavyHand, unstoppable, blackBelt, bossSlayer

    var title: String {
        switch self {
        case .firstWin: L("First win")
        case .warmUp: L("Warm-up")
        case .wildfire: L("Wildfire")
        case .billion: L("Billionaire")
        case .week: L("Steady week")
        case .month: L("Iron month")
        case .hatTrick: L("Hat-trick")
        case .fullHouse: L("Full house")
        case .heavyHand: L("Heavy hand")
        case .unstoppable: L("Unstoppable")
        case .blackBelt: L("Black belt")
        case .bossSlayer: L("Boss slayer")
        }
    }

    /// What it is given for.
    var task: String {
        switch self {
        case .firstWin: L("Win a day")
        case .warmUp: L("10M tokens in a day")
        case .wildfire: L("100M tokens in a day")
        case .billion: L("1B tokens in all")
        case .week: L("Work 7 days in a row")
        case .month: L("Work 30 days in a row")
        case .hatTrick: L("One tool wins 3 days in a row")
        case .fullHouse: L("Three tools on one day")
        case .heavyHand: L("A blow of 1M tokens")
        case .unstoppable: L("25 blows without a break")
        case .blackBelt: L("Take a tool to level 50")
        case .bossSlayer: L("Beat a weekly boss")
        }
    }
}

/// The levels reached and the badges earned. Once given they stay, also when old logs are deleted.
struct Honours: Codable, Equatable {
    enum News: Equatable { case level(String, Int), badge(Badge) }

    private(set) var levels: [String: Int] = [:]
    private(set) var badges: [Badge] = []

    init() {}

    init(snapshot: Snapshot, marks: [DayMarks], calendar: Calendar = .current) {
        let totals = snapshot.periods["all"]?.byProvider ?? []
        levels = Dictionary(totals.filter { $0.tokens.total > 0 }.map { ($0.id, Level.of($0.tokens.total)) }, uniquingKeysWith: max)
        let days = Days(snapshot.daily, calendar), today = LiteBoard.key(snapshot.generatedAt, calendar)
        badges = Badge.allCases.filter { badge in
            switch badge {
            case .firstWin: days.all.contains { $0.key < today }
            case .warmUp: days.most >= 10_000_000
            case .wildfire: days.most >= 100_000_000
            case .billion: totals.reduce(0) { $0 + $1.tokens.total } >= 1_000_000_000
            case .week: days.longestRun >= 7
            case .month: days.longestRun >= 30
            case .hatTrick: days.longestReign(before: today) >= 3
            case .fullHouse: days.all.contains { $0.tools >= 3 }
            case .heavyHand: marks.contains { $0.hardest?.value ?? 0 >= 1_000_000 }
            case .unstoppable: marks.contains { $0.combo?.value ?? 0 >= 25 }
            case .blackBelt: levels.values.contains { $0 >= Rank.black.rawValue }
            case .bossSlayer: WeekBoss(snapshot: snapshot, at: snapshot.generatedAt, calendar: calendar).isBeaten
            }
        }
    }

    /// Takes in what is new and says what that was; the first time it only notes, since all of it was
    /// earned before anyone looked.
    mutating func take(_ next: Honours) -> [News] {
        let isFirst = levels.isEmpty && badges.isEmpty
        let risen = LiteTools.providers.filter { next.levels[$0] ?? 0 > levels[$0] ?? 0 }
        let won = next.badges.filter { !badges.contains($0) }
        for tool in risen { levels[tool] = next.levels[tool] }
        badges += won
        // Level 1 is where everyone starts.
        return isFirst ? [] : risen.filter { next.levels[$0] ?? 0 > 1 }.map { .level($0, next.levels[$0] ?? 1) } + won.map(News.badge)
    }
}

/// The days with use, oldest first.
private struct Days {
    struct Day { let key: String; let ordinal: Int; let tools: Int; let tokens: Int64; let winner: String? }
    let all: [Day]

    init(_ daily: [Snapshot.Day], _ calendar: Calendar) {
        all = daily.compactMap { day in
            let used = day.providers.values.filter { $0.tokens > 0 }
            let parts = day.date.split(separator: "-").compactMap { Int($0) }
            guard !used.isEmpty, parts.count == 3,
                  let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
                  let ordinal = calendar.ordinality(of: .day, in: .era, for: date) else { return nil }
            return Day(key: day.date, ordinal: ordinal, tools: used.count, tokens: used.reduce(0) { $0 + $1.tokens },
                       winner: Standings.Winner(date: date, entries: day.providers).tool)
        }.sorted { $0.ordinal < $1.ordinal }
    }

    var most: Int64 { all.map(\.tokens).max() ?? 0 }
    var longestRun: Int { Self.longest(all) { _, _ in true } }
    /// Most days in a row won by one tool; today is not won yet.
    func longestReign(before today: String) -> Int { Self.longest(all.filter { $0.key < today }) { $0.winner == $1.winner } }

    private static func longest(_ days: [Day], _ goesOn: (Day, Day) -> Bool) -> Int {
        var best = min(days.count, 1), run = best
        for (a, b) in zip(days, days.dropFirst()) {
            run = b.ordinal == a.ordinal + 1 && goesOn(a, b) ? run + 1 : 1
            best = max(best, run)
        }
        return best
    }
}
