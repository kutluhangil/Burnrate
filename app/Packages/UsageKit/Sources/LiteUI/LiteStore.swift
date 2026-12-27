import Foundation
import Observation
import UsageCore

/// The latest state from the core, observed by the menu bar item and the panel.
@MainActor @Observable
public final class LiteStore {
    public private(set) var snapshot: Snapshot?
    public private(set) var sessions: [LiveSession] = []
    public private(set) var problem: String?
    /// When a turn last finished or the stage was clicked: a coin goes up.
    public private(set) var tossedAt: Date?

    public init() {}

    public func handle(_ event: CoreEvent) {
        switch event {
        case .snapshot(let s):
            snapshot = s
            if s.scan.state == "ready" { problem = nil }
        case .activity(let s): sessions = s
        case .problem(let p) where p.source == "core": problem = p.message
        case .done: toss()
        case .problem, .quota: break
        }
    }

    /// Forgets the last readings, before the core starts over other folders.
    public func reset() {
        snapshot = nil
        sessions = []
        problem = nil
    }

    public func toss() { tossedAt = .now }

    public var working: [LiveSession] { sessions.filter(\.isWorking) }

    /// The last tool to write, among those at work.
    public var lead: LiveSession? { working.max { $0.lastEventAt < $1.lastEventAt } }

    /// The tools at work, in the tools' order.
    var cast: [String] {
        let busy = Set(working.map(\.provider))
        return LiteTools.providers.filter(busy.contains)
    }

    /// Whose character is in the menu bar: the tool at work, or the last one that was.
    public var star: String {
        if let lead { return lead.provider }
        if let last = sessions.max(by: { $0.lastEventAt < $1.lastEventAt }) { return last.provider }
        let latest = snapshot?.daily.last { !$0.providers.isEmpty }?.providers
        return latest?.max { $0.value.tokens < $1.value.tokens }?.key ?? "claude"
    }

    /// How far the first read has come, while it runs.
    var scanProgress: Double? { snapshot.flatMap { $0.scan.state == "scanning" ? $0.scan.progress : nil } }
}
