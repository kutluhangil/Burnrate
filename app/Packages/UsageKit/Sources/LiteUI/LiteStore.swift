import Foundation
import Observation
import UsageCore

/// The latest state from the core, observed by the menu bar item and the panel.
@MainActor @Observable
public final class LiteStore {
    public private(set) var snapshot: Snapshot?
    public private(set) var sessions: [LiveSession] = []
    public private(set) var problem: String?

    public init() {}

    public func handle(_ event: CoreEvent) {
        switch event {
        case .snapshot(let s):
            snapshot = s
            if s.scan.state == "ready" { problem = nil }
        case .activity(let s): sessions = s
        case .problem(let p) where p.source == "core": problem = p.message
        case .problem, .done, .quota: break
        }
    }

    /// Forgets the last readings, before the core starts over other folders.
    public func reset() {
        snapshot = nil
        sessions = []
        problem = nil
    }

    var working: [LiveSession] { sessions.filter(\.isWorking) }

    /// The last tool to write, among those at work.
    var lead: LiveSession? { working.max { $0.lastEventAt < $1.lastEventAt } }

    /// How far the first read has come, while it runs.
    var scanProgress: Double? { snapshot.flatMap { $0.scan.state == "scanning" ? $0.scan.progress : nil } }
}
