import Foundation
import UsageCore

/// What the widget shows: the day's score, the limits and the total. The app writes it into the
/// folder the two share, and the widget only reads it.
public struct WidgetBrief: Codable, Equatable, Sendable {
    /// The folder's group; the team's prefix keeps other developers' apps out.
    public static let group = "524A9HK5YP.io.github.kutluhangil.BurnrateLite"
    /// Its kind in WidgetKit.
    public static let kind = "BurnrateLiteScore"
    /// Where a click on the widget leads.
    public static let link = URL(string: "burnrate-lite:panel")!

    struct Limit: Codable, Equatable {
        let window, label: String
        let used: Double
        let isEstimate: Bool
        let resetsAt: Date?
    }

    struct Side: Codable, Equatable {
        let tool: String
        var points: Int
        var isAwake: Bool
        let level: Int
        let coat: Coat
        var limits: [Limit]
    }

    /// The day the score belongs to.
    let day: String
    var sides: [Side]
    var leader: String?
    /// The day's cost or tokens, and how nothing is written.
    var total: String
    let nothing: String
    let screen: String
    let isSample: Bool

    @MainActor
    public init?(store: LiteStore, prefs: LitePreferences, at now: Date = .now, calendar: Calendar = .current) {
        guard let snapshot = store.snapshot, snapshot.scan.state == "ready" else { return nil }
        let board = LiteBoard(snapshot: snapshot, working: store.cast)
        let standings = Standings(snapshot: snapshot, fighters: Standings.cast(board.limits.map(\.id)), at: now, calendar: calendar)
        day = LiteBoard.key(now, calendar)
        leader = standings.leader
        sides = zip(standings.fighters, standings.points).map { tool, points in
            let limits = (board.limits.first { $0.id == tool }?.windows ?? []).filter { !LiteBoard.ToolLimit.isRefuted($0) }.map {
                Limit(window: $0.window, label: $0.label, used: $0.usedPercent.rounded(), isEstimate: $0.source == .estimate,
                      resetsAt: $0.resetsAt)
            }
            return Side(tool: tool, points: points, isAwake: store.cast.contains(tool), level: store.honours.levels[tool] ?? 1,
                        coat: prefs.coat(tool), limits: limits)
        }
        let isToday = snapshot.periods["today"]?.start.map { $0 == LiteBoard.key(now, calendar) } ?? true
        let today = isToday ? snapshot.periods["today"] : nil, money = prefs.display(fx: snapshot.fx)
        func text(_ cost: Double, _ tokens: Int64) -> String {
            prefs.measure == .cost ? Format.money(cost, in: money) : Format.tokens(tokens)
        }
        total = text(today?.cost ?? 0, today?.tokens.total ?? 0)
        nothing = text(0, 0)
        screen = prefs.screen.rawValue
        isSample = store.isSample
    }

    /// Worth showing within a minute; the rest can wait for the next turn.
    public func isNews(since old: WidgetBrief?) -> Bool {
        guard let old else { return true }
        func nearlyFull(_ b: WidgetBrief) -> [String] {
            b.sides.flatMap { side in side.limits.filter { $0.used >= LimitWarning.level }.map { "\(side.tool)/\($0.window)" } }
        }
        return day != old.day || leader != old.leader || isSample != old.isSample || screen != old.screen
            || sides.filter(\.isAwake).map(\.tool) != old.sides.filter(\.isAwake).map(\.tool) || nearlyFull(self) != nearlyFull(old)
    }
}

/// A brief and when it was written.
public struct WidgetNote: Codable, Equatable, Sendable {
    /// Past that without word from the app, nobody is known to be at work.
    static let freshness = 3600.0

    public let at: Date
    public let brief: WidgetBrief

    public init(at: Date, brief: WidgetBrief) { (self.at, self.brief) = (at, brief) }

    // MARK: The file

    private static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetBrief.group)?.appending(path: "widget.json")
    }

    public static func read() -> WidgetNote? {
        file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(WidgetNote.self, from: $0) }
    }

    public func write() throws {
        guard let file = Self.file else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }

    // MARK: Later on

    /// The moments from `now` on at which the picture changes by itself: a limit starts over, word
    /// from the app is overdue, the day ends.
    public func turns(from now: Date, calendar: Calendar = .current) -> [Date] {
        let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0), matchingPolicy: .nextTime) ?? now
        let resets = brief.sides.flatMap { $0.limits.compactMap(\.resetsAt) } + [at.addingTimeInterval(Self.freshness)]
        return [now] + Set(resets.filter { $0 > now && $0 < midnight }).sorted() + [midnight]
    }

    /// What is still known at a later time.
    public func brief(at now: Date, calendar: Calendar = .current) -> WidgetBrief {
        var later = brief
        let isOver = LiteBoard.key(now, calendar) != brief.day
        for i in later.sides.indices {
            later.sides[i].limits.removeAll { $0.resetsAt.map { $0 <= now } ?? false }
            if isOver { later.sides[i].points = 0 }
            if isOver || now.timeIntervalSince(at) >= Self.freshness { later.sides[i].isAwake = false }
        }
        if isOver { (later.leader, later.total) = (nil, brief.nothing) }
        return later
    }
}
