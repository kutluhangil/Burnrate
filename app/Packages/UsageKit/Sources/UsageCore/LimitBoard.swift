import Foundation

/// One limit window as the panel shows it, whichever way it was learned.
public struct LimitCard: Sendable, Equatable, Identifiable {
    /// How the percentage was learned, best first: measured here, asked over the network, estimated
    /// from the plan, or a reading of a window that has since started over.
    public enum Source: Int, Sendable, Comparable {
        case measured, network, estimate, stale
        public static func < (a: Source, b: Source) -> Bool { a.rawValue < b.rawValue }
    }

    public let provider: String
    public let window: String
    public let label: String
    public let usedPercent: Double
    public let resetsAt: Date?
    public let source: Source
    public let pace: Snapshot.Pace?
    /// The plan tier (pro, max-5x…), when the source names one.
    public let plan: String?
    /// The window's length; nil for a per-model exhaustion.
    public var minutes: Int?
    /// When the reading was taken; nil for the network quota.
    public var observedAt: Date?
    /// What the logs here spent in this window and the ones before it, newest first.
    public var spend: [Snapshot.WindowSpend] = []

    public var id: String { "\(provider)/\(window)" }

    public init(provider: String, window: String, label: String, usedPercent: Double, resetsAt: Date?, source: Source,
                pace: Snapshot.Pace?, plan: String?, minutes: Int? = nil, observedAt: Date? = nil, spend: [Snapshot.WindowSpend] = []) {
        self.provider = provider
        self.window = window
        self.label = label
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.source = source
        self.pace = pace
        self.plan = plan
        self.minutes = minutes
        self.observedAt = observedAt
        self.spend = spend
    }

    /// How far through the window `now` is (0…1), when its length and a reset still ahead are known.
    public func elapsed(at now: Date) -> Double? {
        guard let minutes, minutes > 0, let resetsAt, resetsAt > now else { return nil }
        let length = Double(minutes) * 60
        return min(max(1 - resetsAt.timeIntervalSince(now) / length, 0), 1)
    }

    /// The usual lengths of the windows the network quota names without one.
    static func standardMinutes(_ window: String) -> Int? {
        switch window {
        case "session", "gemini-5h", "3p-5h": 300
        case "weekly", "weekly_opus", "weekly_sonnet", "gemini-weekly", "3p-weekly": 10080
        default: nil
        }
    }
    /// A reading of the window running now, not an estimate or an old reading.
    public var isReading: Bool { source == .measured || source == .network }
}

/// Folds the limits the core read or estimated and the network quota into one card per tool and
/// window: the best source wins, and the cards come in the tools' usual order.
public enum LimitBoard {
    static let providerOrder = ["claude", "codex", "antigravity", "gemini", "copilot"]
    static let windowOrder = ["session", "weekly", "weekly_opus", "weekly_sonnet", "monthly"]

    /// `quotaSpend` is what the network quota's windows spent, by card id.
    public static func cards(limits: [Snapshot.Limit], quota: QuotaReport?,
                             quotaSpend: [String: [Snapshot.WindowSpend]] = [:]) -> [LimitCard] {
        var best: [String: LimitCard] = [:]
        func offer(_ card: LimitCard) {
            guard let held = best[card.id] else { best[card.id] = card; return }
            let (first, loser) = held.source <= card.source ? (held, card) : (card, held)
            var winner = first
            if winner.spend.isEmpty { winner.spend = loser.spend }
            if winner.minutes == nil { winner.minutes = loser.minutes }
            best[card.id] = winner
        }
        for limit in limits {
            for w in limit.windows {
                let source: LimitCard.Source = limit.isEstimate ? .estimate : w.isStale ? .stale : .measured
                offer(LimitCard(provider: limit.id, window: w.id, label: w.label, usedPercent: w.usedPercent,
                                resetsAt: w.resetsAt, source: source, pace: w.pace, plan: limit.plan,
                                minutes: w.minutes, observedAt: limit.observedAt, spend: w.spending))
            }
        }
        for p in quota?.providers ?? [] where p.state == "ok" {
            for w in p.windows where w.usedPercent > 0 || w.resetsAt != nil {
                offer(LimitCard(provider: p.id, window: w.id, label: w.label, usedPercent: w.usedPercent,
                                resetsAt: w.resetsAt, source: .network, pace: nil, plan: p.plan,
                                minutes: LimitCard.standardMinutes(w.id), observedAt: quota?.fetchedAt,
                                spend: quotaSpend["\(p.id)/\(w.id)"] ?? []))
            }
        }
        return best.values.sorted { a, b in
            let pa = rank(a.provider, in: providerOrder), pb = rank(b.provider, in: providerOrder)
            if pa != pb { return pa < pb }
            let wa = rank(a.window, in: windowOrder), wb = rank(b.window, in: windowOrder)
            return wa != wb ? wa < wb : a.window < b.window
        }
    }

    /// The fullest window that was actually read, for the menu bar.
    public static func tightest(_ cards: [LimitCard]) -> LimitCard? {
        cards.filter(\.isReading).max { $0.usedPercent < $1.usedPercent }
    }

    private static func rank(_ id: String, in order: [String]) -> Int {
        order.firstIndex(of: id) ?? order.count
    }
}

/// The plan tiers the core can estimate limits for (`--plan`), by provider.
public enum PlanCatalog {
    public static let tiers: [(provider: String, plans: [(id: String, label: String)])] = [
        ("claude", [("pro", "Pro"), ("max-5x", "Max 5x"), ("max-20x", "Max 20x")]),
        ("copilot", [("pro", "Pro"), ("pro-plus", "Pro+"), ("max", "Max"), ("business", "Business"), ("enterprise", "Enterprise")]),
    ]

    public static func label(provider: String, plan: String) -> String? {
        tiers.first { $0.provider == provider }?.plans.first { $0.id == plan }?.label
    }

    /// The `--plan` value: "claude=max-5x,copilot=pro", known tiers only, sorted.
    public static func flag(_ plans: [String: String]) -> String? {
        let parts = plans.sorted { $0.key < $1.key }
            .filter { label(provider: $0.key, plan: $0.value) != nil }
            .map { "\($0.key)=\($0.value)" }
        return parts.isEmpty ? nil : parts.joined(separator: ",")
    }
}
