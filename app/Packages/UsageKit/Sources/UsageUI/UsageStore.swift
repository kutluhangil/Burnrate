import Foundation
import Observation
import UsageCore

/// The latest state from the core, observed by the menu bar and the panel.
@MainActor @Observable
public final class UsageStore {
    public private(set) var snapshot: Snapshot?
    public private(set) var sessions: [LiveSession] = []
    public private(set) var lastUpdate: Date?
    public private(set) var problems: [String: String] = [:]
    public private(set) var quota: QuotaReport?
    /// Increments on every finished turn, so the menu bar can play its hop.
    public private(set) var doneCount = 0
    public private(set) var lastDone: TurnDone?

    /// Claude Code's status line hook: the one limit source that needs the user's Allow.
    public let claudeHook: ClaudeHook

    /// Called for every finished turn (sound, hop).
    public var onDone: (@MainActor (TurnDone) -> Void)?

    public init(claudeHook: ClaudeHook = ClaudeHook()) {
        self.claudeHook = claudeHook
    }

    public func handle(_ event: CoreEvent) {
        switch event {
        case .snapshot(let s):
            snapshot = s
            lastUpdate = .now
            if s.scan.state == "ready" { problems["core"] = nil }
        case .activity(let s, _):
            sessions = s
        case .done(let d):
            doneCount += 1
            lastDone = d
            onDone?(d)
        case .problem(let p):
            problems[p.source] = p.message
        case .quota(let q):
            quota = q
        }
    }

    public var working: [LiveSession] { sessions.filter(\.isWorking) }
    public var isWorking: Bool { !working.isEmpty }
    public var isScanning: Bool { snapshot?.scan.state == "scanning" }

    /// The provider whose log grew most recently, for the character's colour.
    public var leadProvider: String? { working.max { $0.lastEventAt < $1.lastEventAt }?.provider }

    public func period(_ id: String) -> Snapshot.Period? { snapshot?.periods[id] }

    /// Every limit window, one card each; the network quota only when it is turned on.
    public func limitCards(network: Bool) -> [LimitCard] {
        LimitBoard.cards(limits: snapshot?.measuredLimits ?? [], quota: network ? quota : nil,
                         quotaSpend: snapshot?.spendOfQuotaWindows ?? [:])
    }
}
