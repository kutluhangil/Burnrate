import DotKit
import SwiftUI
import UsageCore

/// Subscription limits: a "Limits" title on the sand, then one small tile per window with how much
/// is used, where it is heading and when it starts over. Network problems follow as notes.
struct LimitsSection: View {
    let cards: [LimitCard]
    var problems: [QuotaReport.Provider] = []
    var columns = 2
    /// One tile per tool, three across, each with all of that tool's windows; clicking one opens
    /// the tool's page.
    var open: ((String) -> Void)?

    static func problems(in report: QuotaReport?) -> [QuotaReport.Provider] {
        (report?.providers ?? []).filter { $0.state != "missing" && $0.state != "ok" }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: Dot.gap) {
                HStack {
                    Text(L("Limits"))
                    Spacer()
                    // The tiles count what is used; tools such as CodexBar show what is left.
                    if open != nil { Text(L("used")) }
                }
                .font(Dot.label).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                if let open {
                    let groups = Self.byProvider(cards)
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(groups, id: \.provider) { group in
                            ToolLimitTile(provider: group.provider, cards: group.cards, now: context.date) { open(group.provider) }
                        }
                        // Fewer than three tools keep the tiles a third wide.
                        ForEach(0..<max(0, 3 - groups.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Dot.gap), count: columns), spacing: Dot.gap) {
                        ForEach(cards) { LimitTile(card: $0, now: context.date) }
                    }
                }
                ForEach(problems, id: \.id) { p in
                    Text(verbatim: "\(Theme.providerName(p.id)): \(Self.problem(p))")
                        .font(Dot.small).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                }
            }
        }
    }

    /// Cards by tool: Claude, Codex and Antigravity first, then any other, at most three tools.
    static func byProvider(_ cards: [LimitCard]) -> [(provider: String, cards: [LimitCard])] {
        let order = PanelPage.providers + cards.map(\.provider).filter { !PanelPage.providers.contains($0) }
        var seen: Set<String> = []
        return order.filter { seen.insert($0).inserted }
            .map { id in (id, cards.filter { $0.provider == id }) }
            .filter { !$0.1.isEmpty }
            .prefix(3)
            .map { $0 }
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

/// One tool's limits in a third of the panel: its mark and name, the tightest window in dots, then
/// a short bar per window, and when the tightest starts over (or where its pace is heading).
private struct ToolLimitTile: View {
    let provider: String
    let cards: [LimitCard]
    let now: Date
    let open: () -> Void

    private var tightest: LimitCard { LimitBoard.tightest(cards) ?? cards.max { $0.usedPercent < $1.usedPercent } ?? cards[0] }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    ProviderLogo(provider: provider, size: 13)
                    Text(verbatim: Theme.providerName(provider)).lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(Dot.ink2)
                GeometryReader { geo in
                    let text = LimitText.percent(tightest)
                    DotMatrixText(text: text, dot: DotFont.fit(text, dot: 3, width: geo.size.width), color: color)
                }
                .frame(height: DotFont.size(of: "0", dot: 3).height)
                .padding(.top, 9).padding(.bottom, 8)
                VStack(spacing: 4) {
                    ForEach(cards.prefix(3)) { WindowBar(card: $0) }
                }
                Text(verbatim: footer)
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(paceColor)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.top, 6)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dotTile(radius: 15)
            .contentShape(.rect(cornerRadius: 15))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("Opens the tool's page"))
    }

    private var color: Color {
        if tightest.source == .stale { return Dot.ink2 }
        return tightest.usedPercent >= 90 ? Theme.over : Dot.ink
    }

    private var warning: Snapshot.Pace? {
        cards.compactMap(\.pace).first { $0.risk != "healthy" || $0.exhaustsAt != nil }
    }

    /// Where a pace is heading when one says something ("→ 97%", "full 14:20"), else the reset.
    private var footer: String {
        if let warning { return LimitText.shortPace(warning, now: now) }
        return tightest.resetsAt.map { LimitText.shortReset($0, now: now) } ?? " "
    }

    private var paceColor: Color { warning.map { LimitText.riskColor($0.risk) } ?? Dot.ink2 }

    private var help: String {
        var lines = [Theme.providerName(provider)]
        for card in cards {
            var line = LimitText.windowName(card) + " · " + L("\(LimitText.percent(card)) used, \(String(Int((100 - card.usedPercent).rounded())))% left")
            if let reset = card.resetsAt { line += " · " + LimitText.reset(reset, now: now) }
            if let pace = card.pace { line += " · " + LimitText.pace(pace, now: now) }
            if let badge = LimitText.badge(card.source) { line += " (\(badge))" }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}

/// A window inside a tool's tile: its short name, a bar of what is used, and the percent.
private struct WindowBar: View {
    let card: LimitCard

    var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: LimitText.barName(card))
                .lineLimit(1).truncationMode(.tail)
                .frame(width: 34, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Dot.ink.opacity(0.14))
                    Capsule().fill(fill).frame(width: max(geo.size.width * min(card.usedPercent / 100, 1), 2))
                }
            }
            .frame(height: 3)
            Text(verbatim: "\(Int(card.usedPercent.rounded()))")
                .monospacedDigit()
                .frame(width: 20, alignment: .trailing)
        }
        .font(.system(size: 9.5))
        .foregroundStyle(Dot.ink2)
    }

    private var fill: Color {
        if card.source == .stale { return Dot.ink2 }
        return card.usedPercent >= 90 ? Theme.over : Dot.ink.opacity(0.85)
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

    /// The window's name inside a tool's tile: a model window without its vendor prefix
    /// ("3.8-pro-high" for "gemini-3.8-pro-high").
    static func barName(_ card: LimitCard) -> String {
        let name = windowName(card)
        guard card.window.hasPrefix("model:") else { return name }
        for prefix in ["gemini-", "claude-", "gpt-"] where name.hasPrefix(prefix) { return String(name.dropFirst(prefix.count)) }
        return name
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
            return L("full by \(when(end, now: now))")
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

    /// "↻ 2h 10m", or "↻ Sun 13" when it is more than two days away.
    static func shortReset(_ reset: Date, now: Date) -> String {
        let s = reset.timeIntervalSince(now)
        if s <= 0 { return L("resetting") }
        if s > 2 * 86400 { return "↻ " + reset.formatted(.dateTime.weekday(.abbreviated).day()) }
        return "↻ " + Format.duration(Int64(s), hour: L("h"), minute: L("m"))
    }

    /// "full 14:20" when the pace runs out before the reset, else "→ 78%".
    static func shortPace(_ pace: Snapshot.Pace, now: Date) -> String {
        if let end = pace.exhaustsAt { return L("full \(when(end, now: now))") }
        return "→ \(Int(pace.projectedPercent.rounded()))%"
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
