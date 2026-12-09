import SwiftUI
import UsageCore

/// Subscription limits: a "Limits" title on the sand, then one small tile per window with how much
/// is used, where it is heading and when it starts over. Network problems follow as notes.
struct LimitsSection: View {
    let cards: [LimitCard]
    var problems: [QuotaReport.Provider] = []
    var columns = 2

    static func problems(in report: QuotaReport?) -> [QuotaReport.Provider] {
        (report?.providers ?? []).filter { $0.state != "missing" && $0.state != "ok" }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: Dot.gap) {
                Text(L("Limits")).font(Dot.label).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Dot.gap), count: columns), spacing: Dot.gap) {
                    ForEach(cards) { LimitTile(card: $0, now: context.date) }
                }
                ForEach(problems, id: \.id) { p in
                    Text(verbatim: "\(Theme.providerName(p.id)): \(Self.problem(p))")
                        .font(Dot.small).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                }
            }
        }
    }

    static func problem(_ p: QuotaReport.Provider) -> String {
        switch p.state {
        case "expired": L("sign-in expired; using the tool renews it")
        case "limited": L("asked to wait; trying again later")
        default: p.error ?? L("could not be read")
        }
    }
}

private struct LimitTile: View {
    let card: LimitCard
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DotLabel(text: Theme.providerName(card.provider), dot: Theme.providerColor(card.provider),
                     trailing: LimitText.windowName(card))
            DotMatrixText(text: LimitText.percent(card), dot: 3, color: color)
                .padding(.top, 10).padding(.bottom, 9)
            DrawIn { TickSlider(fraction: card.usedPercent / 100, progress: $0) }
            HStack(spacing: 4) {
                Text(verbatim: card.resetsAt.map { LimitText.reset($0, now: now) } ?? planText)
                    .foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 2)
                if let badge = LimitText.badge(card.source) { Chip(text: badge) }
            }
            .font(Dot.small)
            .padding(.top, 6)
            if let pace = card.pace {
                Text(verbatim: LimitText.pace(pace, now: now))
                    .font(Dot.small).foregroundStyle(LimitText.riskColor(pace.risk))
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.top, 3)
            }
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dotTile()
        .help(LimitText.sourceNote(card.source))
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        if card.source == .stale { return Dot.ink2 }
        return card.usedPercent >= 90 ? Theme.over : Dot.ink
    }

    private var planText: String {
        card.plan.map { PlanCatalog.label(provider: card.provider, plan: $0) ?? $0.capitalized } ?? " "
    }
}

/// Words for limit tiles and the menu bar.
public enum LimitText {
    /// Short window names that fit beside the tool's name.
    public static func windowName(_ card: LimitCard) -> String {
        switch card.window {
        case "session", "gemini-5h", "3p-5h": return L("5 h")
        case "weekly", "gemini-weekly", "3p-weekly": return L("7 d")
        case "weekly_opus": return L("Opus 7 d")
        case "weekly_sonnet": return L("Sonnet 7 d")
        case "monthly": return L("Month")
        default:
            return card.window.hasPrefix("model:") ? String(card.window.dropFirst(6)) : card.label
        }
    }

    /// "44%", "~20%" for an estimate.
    static func percent(_ card: LimitCard) -> String {
        (card.source == .estimate ? "~" : "") + "\(Int(card.usedPercent.rounded()))%"
    }

    static func badge(_ source: LimitCard.Source) -> String? {
        switch source {
        case .measured: nil
        case .network: L("live")
        case .estimate: L("estimate")
        case .stale: L("old")
        }
    }

    static func sourceNote(_ source: LimitCard.Source) -> String {
        switch source {
        case .measured: L("Read on this Mac.")
        case .network: L("Asked from the service over the network.")
        case .estimate: L("Estimated from your plan and the spending here; not a reading.")
        case .stale: L("The last reading; the window has started over since.")
        }
    }

    /// "full by 14:20" when the pace runs out before the reset, else "→ 78% by reset".
    static func pace(_ pace: Snapshot.Pace, now: Date) -> String {
        if let end = pace.exhaustsAt {
            let time = Calendar.current.isDate(end, inSameDayAs: now)
                ? end.formatted(date: .omitted, time: .shortened)
                : end.formatted(.dateTime.weekday(.abbreviated).hour().minute())
            return L("full by \(time)")
        }
        return L("→ \(String(Int(pace.projectedPercent.rounded())))% by reset")
    }

    static func riskColor(_ risk: String) -> Color {
        switch risk {
        case "over": Theme.over
        case "at_risk": Dot.orange
        default: Dot.ink2
        }
    }

    /// "resets in 2h 10m", or the day when it is more than two days away.
    static func reset(_ reset: Date, now: Date) -> String {
        let s = reset.timeIntervalSince(now)
        if s <= 0 { return L("resetting") }
        if s > 2 * 86400 { return L("resets \(reset.formatted(.dateTime.weekday(.abbreviated).day()))") }
        return L("resets in \(Format.duration(Int64(s), hour: L("h"), minute: L("m")))")
    }
}

/// Claude Code's sub-agents in the last hour, far past this user's usual agent hour.
struct BurstTile: View {
    let burst: Snapshot.Burst
    @Environment(\.currency) private var currency

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "bolt.fill").font(.system(size: 12)).foregroundStyle(Dot.orange).padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("\(Theme.providerName(burst.provider)) sub-agents: \(Format.multiple(burst.factor)) your usual hour"))
                    .font(Dot.row).fixedSize(horizontal: false, vertical: true)
                Text(verbatim: detail).font(Dot.small).foregroundStyle(Dot.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Dot.padding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
        .help(L("Sub-agent tokens since \(burst.since.formatted(date: .omitted, time: .shortened)), against the median of your earlier agent hours."))
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        var parts = [L("\(Format.tokens(burst.tokens)) tokens"), L("last hour")]
        if burst.cost > 0 {
            parts.insert("~" + Format.money(burst.cost, in: currency) + (burst.unpricedTokens > 0 ? "+" : ""), at: 1)
        }
        return parts.joined(separator: " · ")
    }
}
