import Foundation
import Observation
import UsageCore

/// The latest state from the core, observed by the menu bar item and the panel.
@MainActor @Observable
public final class LiteStore {
    public private(set) var snapshot: Snapshot?
    public private(set) var sessions: [LiveSession] = []
    /// Sub-agents at work by tool.
    private(set) var agents: [String: Int] = [:]
    public private(set) var problem: String?
    /// When a turn last finished: the menu bar's character hops.
    public private(set) var hoppedAt: Date?

    /// What happened since the arena last looked.
    private(set) var calls: [Referee.Call] = []
    /// The arena is on screen; blows nobody sees are not kept.
    @ObservationIgnored var isWatched = false
    private var referee: Referee
    /// The levels and badges kept so far.
    private var kept = Honours()
    /// The last day whose winner was celebrated.
    private var celebrated: String?
    /// The last week whose boss was beaten; empty before the first one, nil before the first look.
    @ObservationIgnored private var slain: String?
    private(set) var isSample = false
    @ObservationIgnored private var warnings: WarningLog
    @ObservationIgnored private let defaults: UserDefaults?

    /// `defaults` keeps the days' best marks; without it nothing is kept.
    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        let marks = defaults?.data(forKey: Key.marks).flatMap { try? JSONDecoder().decode([DayMarks].self, from: $0) }
        referee = Referee(marks: marks ?? [])
        celebrated = defaults?.string(forKey: Key.celebrated)
        slain = defaults?.string(forKey: Key.slain)
        warnings = WarningLog(defaults: defaults)
        kept = defaults?.data(forKey: Key.honours).flatMap { try? JSONDecoder().decode(Honours.self, from: $0) } ?? Honours()
    }

    private enum Key {
        static let marks = "arenaMarks"
        static let celebrated = "arenaCelebrated"
        static let honours = "arenaHonours"
        static let slain = "arenaBoss"
    }

    public func handle(_ event: CoreEvent) {
        switch event {
        case .snapshot(let s):
            if s.scan.state == "ready" {
                problem = nil
                judge(s)
            }
            snapshot = s
        case .activity(let s, let a): (sessions, agents) = (s, a)
        case .problem(let p) where p.source == "core": problem = p.message
        case .done: hoppedAt = .now
        case .problem, .quota: break
        }
    }

    /// Shows made-up usage; nothing of it is kept.
    public func rehearse(_ events: [CoreEvent]) {
        isSample = true
        events.forEach(handle)
    }

    /// Forgets the last readings, before the core starts over other folders.
    public func reset() {
        snapshot = nil
        sessions = []
        agents = [:]
        calls = []
        problem = nil
        isSample = false
        referee.reset()
    }

    /// The limits that passed 90 % since the last time; made-up usage warns of nothing.
    public func takeWarnings(locale: Locale = .current) -> [LimitWarning] {
        guard !isSample, let snapshot, snapshot.scan.state == "ready" else { return [] }
        return warnings.take(LimitWarning.due(in: snapshot, at: snapshot.generatedAt, locale: locale))
    }

    // MARK: The fight

    private func judge(_ s: Snapshot) {
        guard !isSample else { return }
        let before = referee.marks
        for call in referee.read(s, working: Set(cast)) {
            switch call {
            case .blow: if isWatched { calls.append(call) }
            case .lead(let from, let to):
                // Only the last change of the lead matters to someone who was away.
                var origin = from
                calls.removeAll { if case .lead(let first, _) = $0 { origin = first; return true } else { return false } }
                if origin != to { calls.append(.lead(from: origin, to: to)) }
            case .rise, .news, .bossDown: if !calls.contains(call) { calls.append(call) }
            }
        }
        if referee.marks != before { defaults?.set(try? JSONEncoder().encode(referee.marks), forKey: Key.marks) }
        fell(s)
        honour(s)
    }

    /// The boss falls once a week. One that was beaten before anyone looked is only noted.
    private func fell(_ s: Snapshot) {
        let boss = WeekBoss(snapshot: s, at: s.generatedAt), before = slain, next = boss.isBeaten ? boss.week : before ?? ""
        guard next != before else { return }
        slain = next
        defaults?.set(next, forKey: Key.slain)
        if before != nil { calls.append(.bossDown) }
    }

    /// This week's boss, once there are numbers to give it a size.
    func boss(at now: Date = .now) -> WeekBoss? {
        guard let snapshot, !snapshot.daily.isEmpty else { return nil }
        return WeekBoss(snapshot: snapshot, at: now)
    }

    private func honour(_ s: Snapshot) {
        let before = kept
        for news in kept.take(Honours(snapshot: s, marks: referee.marks)) {
            // Of several levels at once only the last one counts.
            if case .level(let tool, _) = news {
                calls.removeAll { if case .news(.level(tool, _)) = $0 { true } else { false } }
            }
            calls.append(.news(news))
        }
        if kept != before { defaults?.set(try? JSONEncoder().encode(kept), forKey: Key.honours) }
    }

    /// The levels and badges; made-up usage has made-up ones.
    var honours: Honours {
        guard isSample, let snapshot else { return kept }
        return Honours(snapshot: snapshot, marks: [])
    }

    /// Hands the calls over to the arena.
    func takeCalls() -> [Referee.Call] {
        defer { calls = [] }
        return calls
    }

    func combo(_ tool: String) -> Int { referee.combo(tool) }

    /// Yesterday's ceremony, whether it was shown or not.
    func ceremony(_ standings: Standings, calendar: Calendar = .current) -> Ceremony? {
        Ceremony(standings, marks: { isSample ? nil : referee.marks(on: $0) }, calendar: calendar)
    }

    /// Yesterday's ceremony once. The first run only notes the day: that fight was before its time.
    func takeCeremony(_ standings: Standings, calendar: Calendar = .current) -> Ceremony? {
        guard !isSample, let snapshot, snapshot.scan.state == "ready", let day = standings.week.last else { return nil }
        let key = LiteBoard.key(day.date, calendar), previous = celebrated
        guard key != previous else { return nil }
        celebrated = key
        defaults?.set(key, forKey: Key.celebrated)
        return previous == nil || key < previous ?? "" ? nil : ceremony(standings, calendar: calendar)
    }

    /// The week `back` weeks ago, for its card.
    func week(back: Int, at now: Date = .now, calendar: Calendar = .current) -> WeekReport? {
        WeekReport(snapshot: snapshot, back: back, marks: { isSample ? nil : referee.marks(on: $0) }, at: now, calendar: calendar)
    }

    // MARK: Who works

    public var working: [LiveSession] { sessions.filter(\.isWorking) }

    /// The last tool to write, among those at work.
    public var lead: LiveSession? { working.max { $0.lastEventAt < $1.lastEventAt } }

    /// The tools at work, in the tools' order. A tool waiting for its sub-agents works too.
    var cast: [String] {
        let busy = Set(working.map(\.provider)).union(agents.filter { $0.value > 0 }.keys)
        return LiteTools.providers.filter(busy.contains)
    }

    /// Whose character is in the menu bar: the tool at work, or the last one that was.
    public var star: String {
        if let lead { return lead.provider }
        if let last = sessions.max(by: { $0.lastEventAt < $1.lastEventAt }) { return last.provider }
        let latest = snapshot?.daily.last { !$0.providers.isEmpty }?.providers
        return latest?.max { $0.value.tokens < $1.value.tokens }?.key ?? "claude"
    }

    /// How far the first read has come, while it runs. Until the core's first word that is nothing yet.
    var scanProgress: Double? {
        guard let snapshot else { return isSample ? nil : 0 }
        return snapshot.scan.state == "scanning" ? snapshot.scan.progress : nil
    }

    /// The same while there are no numbers to show either: a zero would be wrong.
    var blankProgress: Double? { snapshot?.daily.isEmpty ?? true ? scanProgress : nil }
}
