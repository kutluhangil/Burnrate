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

    public var id: String { "\(provider)/\(window)" }
    /// A reading of the window running now, not an estimate or an old reading.
    public var isReading: Bool { source == .measured || source == .network }
}

/// Folds the limits the core read or estimated and the network quota into one card per tool and
/// window: the best source wins, and the cards come in the tools' usual order.
public enum LimitBoard {
    static let providerOrder = ["claude", "codex", "antigravity", "gemini", "copilot"]
    static let windowOrder = ["session", "weekly", "weekly_opus", "weekly_sonnet", "monthly"]

    public static func cards(limits: [Snapshot.Limit], quota: QuotaReport?) -> [LimitCard] {
        var best: [String: LimitCard] = [:]
        func offer(_ card: LimitCard) {
            if let held = best[card.id], held.source <= card.source { return }
            best[card.id] = card
        }
        for limit in limits {
            for w in limit.windows {
                let source: LimitCard.Source = limit.isEstimate ? .estimate : w.isStale ? .stale : .measured
                offer(LimitCard(provider: limit.id, window: w.id, label: w.label, usedPercent: w.usedPercent,
                                resetsAt: w.resetsAt, source: source, pace: w.pace, plan: limit.plan))
            }
        }
        for p in quota?.providers ?? [] where p.state == "ok" {
            for w in p.windows where w.usedPercent > 0 || w.resetsAt != nil {
                offer(LimitCard(provider: p.id, window: w.id, label: w.label, usedPercent: w.usedPercent,
                                resetsAt: w.resetsAt, source: .network, pace: nil, plan: p.plan))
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
