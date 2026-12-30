import Foundation
import UsageCore

/// What the numbers count.
public enum Measure: String, CaseIterable, Sendable {
    case cost, tokens
}

/// The snapshot arranged for the panel. Plain values, so it is tested without a view.
struct LiteBoard: Equatable {
    /// One tool's subscription limits.
    struct ToolLimit: Equatable, Identifiable {
        let id: String
        /// Shortest window first; empty without a reading or an estimate.
        let windows: [LimitCard]
        /// The fullest window, which decides when the tool stops.
        var tightest: LimitCard? { windows.filter { !Self.isRefuted($0) }.max { $0.usedPercent < $1.usedPercent } }
        var isEstimate: Bool { windows.contains { $0.source == .estimate } }
        /// No tool lets a limit be passed, so an estimate over 100 % has the ceiling wrong and says
        /// nothing about what is left.
        static func isRefuted(_ card: LimitCard) -> Bool { card.source == .estimate && card.usedPercent > 100 }
        /// Antigravity only logs a limit once it is hit, so silence means none was.
        var isClear: Bool { windows.isEmpty && id == "antigravity" }
        var canEstimate: Bool { windows.isEmpty && PlanCatalog.tiers.contains { $0.provider == id } }
    }

    static let mostLimits = 3

    /// The tools used lately, with a reading or at work now; those at work come before the others
    /// when there are too many, in the tools' order.
    let limits: [ToolLimit]
    /// The period's tools, largest first.
    let tools: [Snapshot.ProviderTotal]
    /// Models of the period without a price.
    let unpriced: [String]

    init(snapshot: Snapshot?, period: String = "today", working: [String] = []) {
        let daily = snapshot?.daily ?? []
        let cards = Dictionary(grouping: LimitBoard.cards(limits: snapshot?.measuredLimits ?? [], quota: nil)
            .filter { $0.source != .stale }, by: \.provider)
        let lately = Set(daily.suffix(35).flatMap { $0.providers.keys })
        let idle = LiteTools.providers.filter { !working.contains($0) && (lately.contains($0) || cards[$0] != nil) }
        let shown = (working + idle).prefix(Self.mostLimits)
        limits = LiteTools.providers.filter(shown.contains).map {
            ToolLimit(id: $0, windows: (cards[$0] ?? []).sorted { ($0.minutes ?? .max) < ($1.minutes ?? .max) })
        }
        let totals = snapshot?.periods[period]?.byProvider ?? []
        tools = totals.filter { $0.tokens.total > 0 }.sorted { ($0.cost, $0.tokens.total) > ($1.cost, $1.tokens.total) }
        unpriced = tools.contains { $0.unpricedTokens > 0 } ? snapshot?.coverage.unpricedModels ?? [] : []
    }

    /// The core's day key, "2026-12-27", in the calendar's time zone.
    static func key(_ day: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Numbers short enough for the dot font: "$6.1", "$184", "8.2M".
enum ShortNumber {
    static func text(_ value: Double, measure: Measure, currency: CurrencyDisplay, locale: Locale = .current) -> String {
        if measure == .tokens { return trim(value, locale) }
        return currency.symbol + trim(value * currency.rate, locale)
    }

    private static func trim(_ v: Double, _ locale: Locale) -> String {
        let (scaled, suffix): (Double, String) = switch v {
        case 999_500_000...: (v / 1e9, "B")
        case 999_500...: (v / 1e6, "M")
        case 999.5...: (v / 1e3, "K")
        default: (v, "")
        }
        let digits = scaled == 0 || scaled >= 9.95 ? 0 : 1
        return scaled.formatted(.number.precision(.fractionLength(0...digits)).grouping(.never).locale(locale)) + suffix
    }
}
