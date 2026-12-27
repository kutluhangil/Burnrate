import SwiftUI
import UsageCore

/// A dark well in the slab with an engraved title.
struct Tile<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text(title).engraved().lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                trailing
            }
            .frame(height: 11)
            content
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .well()
    }
}

extension Tile where Trailing == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, trailing: { EmptyView() }, content: content)
    }
}

/// The subscription limits, a card for each tool.
struct LimitCards: View {
    let limits: [LiteBoard.ToolLimit]
    @Bindable var prefs: LitePreferences
    let now: Date

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Text(L("Limits")).engraved()
                Spacer()
                Text(L("used")).engraved()
            }
            .padding(.horizontal, Slab.inset)
            HStack(spacing: Slab.gap) {
                ForEach(limits) { LimitTile(limit: $0, prefs: prefs, now: now) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct LimitTile: View {
    let limit: LiteBoard.ToolLimit
    @Bindable var prefs: LitePreferences
    let now: Date
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Rectangle().fill(LiteTools.color(limit.id)).frame(width: Slab.dot, height: Slab.dot)
                Text(LiteTools.shortName(limit.id)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer(minLength: 0)
            }
            headline.frame(height: 26, alignment: .leading).padding(.top, 9).padding(.bottom, 9)
            if limit.windows.isEmpty { hint } else { windows }
            Spacer(minLength: 0)
        }
        .padding(11)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .well()
        .accessibilityElement(children: .contain)
    }

    private var headline: some View {
        let used = limit.tightest?.usedPercent
        let text = limit.isPastPlan ? "OVER"
            : used.map { (limit.isEstimate ? "~" : "") + "\(Int($0.rounded()))%" } ?? (limit.isClear ? "OK" : "--")
        return PixelText(text: text, pixel: PixelText.fit(text, sizes: [3.5, 3, 2.5], width: 88),
                         color: used.map(Self.ink) ?? (limit.isClear ? Ink.mint : Ink.engraved))
    }

    private var windows: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(limit.windows.prefix(2)) { card in
                HStack(spacing: 0) {
                    Text(name(card)).readout().lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    DotBar(runs: [(Self.ink(card.usedPercent), Self.lit(card.usedPercent))], count: Self.dots, pitch: 5, dot: 4)
                    Text(verbatim: card.usedPercent > 100 ? "100+" : String(Int(card.usedPercent.rounded()))).readout()
                        .frame(width: 27, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if limit.isEstimate {
                planMenu {
                    if limit.isPastPlan {
                        Text(L("Change plan")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.sun)
                            .help(L("You used more than this plan is thought to hold. Pick the plan you have."))
                    } else {
                        Text(L("estimate")).readout()
                    }
                }
            } else if let reset = limit.tightest?.resetsAt, reset > now {
                Text(verbatim: "↻ \(resetText(reset))").readout().lineLimit(1)
                    .help(L("Resets \(reset.formatted(.dateTime.month().day().hour().minute().locale(locale)))"))
            }
        }
    }

    @ViewBuilder private var hint: some View {
        if limit.canEstimate {
            planMenu {
                Text(L("Choose plan")).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.sun)
            }
        } else {
            Text(limit.isClear ? L("No limit hit in the logs") : L("No reading in the logs yet"))
                .font(.system(size: 10.5)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func planMenu(@ViewBuilder label: () -> some View) -> some View {
        Menu {
            PlanPicker(provider: limit.id, prefs: prefs).pickerStyle(.inline)
        } label: {
            label().contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("The logs hold no limits for this tool. Its plan and your own usage give an estimate."))
    }

    private static let dots = 7

    private static func lit(_ percent: Double) -> Int { min(Int((percent / 100 * Double(dots)).rounded(.up)), dots) }

    private static func ink(_ percent: Double) -> Color { percent >= 90 ? Ink.warn : percent >= 70 ? Ink.sun : Ink.text }

    private func name(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("5 h")
        case "weekly": L("7 d")
        case "monthly": L("Month")
        default: card.label
        }
    }

    /// "6h 53m" within a day, "Tue 29" beyond it.
    private func resetText(_ reset: Date) -> String {
        let left = reset.timeIntervalSince(now)
        return left < 86400 ? Format.duration(Int64(left), hour: L("h"), minute: L("m"))
            : reset.formatted(.dateTime.weekday(.abbreviated).day().locale(locale))
    }
}

/// The subscription a tool's limits are estimated from.
struct PlanPicker: View {
    let provider: String
    @Bindable var prefs: LitePreferences

    var body: some View {
        let plan = Binding(get: { prefs.plans[provider] ?? "" }, set: { prefs.plans[provider] = $0.isEmpty ? nil : $0 })
        Picker(L("Plan"), selection: plan) {
            Text(L("None")).tag("")
            ForEach(PlanCatalog.tiers.first { $0.provider == provider }?.plans ?? [], id: \.id) { Text(verbatim: $0.label).tag($0.id) }
        }
        .labelsHidden()
    }
}

/// All tokens of the period over the last 24 hours, or days.
struct TokensTile: View {
    let period: Snapshot.Period
    let board: LiteBoard
    @Environment(\.locale) private var locale

    var body: some View {
        let total = Format.tokens(period.tokens.total, locale: locale)
        Tile(title: L("Tokens")) {
            PixelText(text: total, pixel: PixelText.fit(total, sizes: [3.5, 3, 2.5], width: 150))
            Canvas { context, _ in
                for (x, level) in board.activity.enumerated() {
                    for y in 0..<3 {
                        context.fill(Path(CGRect(x: CGFloat(x) * 6.4, y: CGFloat(2 - y) * 6, width: 4.5, height: 4.5)),
                                     with: .color(level > y ? Ink.text : Ink.off))
                    }
                }
            }
            .frame(width: 152, height: 17)
            .accessibilityHidden(true)
        }
    }
}

/// Active time as h:mm, and each tool's share of it.
struct ActiveTile: View {
    let period: Snapshot.Period

    var body: some View {
        let clock = String(format: "%lld:%02lld", period.activeS / 3600, (period.activeS % 3600) / 60)
        Tile(title: L("Active time")) {
            PixelText(text: clock, pixel: PixelText.fit(clock, sizes: [3.5, 3, 2.5], width: 150))
                .accessibilityLabel(Format.duration(period.activeS, hour: L("h"), minute: L("m")))
            let shares = LiteBoard.share(period.byProvider.filter { $0.activeS > 0 }.map { ($0.id, Double($0.activeS)) }, dots: Self.dots)
            VStack(spacing: 2) {
                ForEach(0..<2, id: \.self) { _ in
                    DotBar(runs: shares.map { (LiteTools.color($0.id), $0.dots) }, count: Self.dots, pitch: 8, dot: 6)
                }
            }
            .frame(height: 17, alignment: .bottom)
        }
    }

    private static let dots = 19
}

/// The days as columns of dots in the tools' colours; a day under the pointer reads out.
struct SpendTile: View {
    let board: LiteBoard
    let prefs: LitePreferences
    let currency: CurrencyDisplay
    @State private var pointed: Int?
    @Environment(\.locale) private var locale
    private static let rows = 7
    private static let columns = 42
    private static let pitch: CGFloat = 8.2

    var body: some View {
        let peak = board.days.map(\.value).max() ?? 0
        let wide = Self.columns / max(board.days.count, 1)
        Tile(title: prefs.measure == .cost ? L("Spend by day") : L("Tokens by day"), trailing: {
            Text(caption(peak)).readout().lineLimit(1)
        }, content: {
            Canvas { context, _ in
                for (i, day) in board.days.enumerated() {
                    let inks = LiteBoard.dots(day, peak: peak, rows: Self.rows)
                        .flatMap { Array(repeating: LiteTools.color($0.id), count: $0.dots) }
                    let faded = pointed.map { $0 != i } ?? false
                    for column in 0..<max(wide - 1, 1) {
                        for y in 0..<Self.rows {
                            let corner = CGPoint(x: CGFloat(i * wide + column) * Self.pitch, y: CGFloat(Self.rows - 1 - y) * Self.pitch)
                            context.fill(Path(CGRect(origin: corner, size: CGSize(width: 6.2, height: 6.2))),
                                         with: .color(y < inks.count ? inks[y].opacity(faded ? 0.4 : 1) : Ink.off))
                        }
                    }
                }
            }
            .frame(width: CGFloat(Self.columns) * Self.pitch, height: CGFloat(Self.rows) * Self.pitch - 2)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let at) = phase, board.days.indices.contains(Int(at.x / Self.pitch) / wide) {
                    pointed = Int(at.x / Self.pitch) / wide
                } else {
                    pointed = nil
                }
            }
            HStack {
                Text(board.days.first.map { date($0.date) } ?? "")
                Spacer()
                Text(L("Today"))
            }
            .readout()
        })
        .accessibilityElement(children: .combine)
    }

    private func caption(_ peak: Double) -> String {
        guard let pointed, board.days.indices.contains(pointed) else { return L("top \(short(peak))") }
        return "\(date(board.days[pointed].date)) · \(short(board.days[pointed].value))"
    }

    private func date(_ day: Date) -> String { day.formatted(.dateTime.month(.abbreviated).day().locale(locale)) }

    private func short(_ value: Double) -> String { ShortNumber.text(value, measure: prefs.measure, currency: currency, locale: locale) }
}

/// What each tool used in the period.
struct ToolsTile: View {
    let board: LiteBoard
    let sessions: Int
    let currency: CurrencyDisplay
    @Environment(\.locale) private var locale

    var body: some View {
        Tile(title: L("Tools"), trailing: { Text(L("\(String(sessions)) sessions")).readout() }, content: {
            ForEach(board.tools, id: \.id) { tool in
                HStack(spacing: 8) {
                    PixelArtView(art: ToolCharacter.of(tool.id).asleep, inks: ToolCharacter.of(tool.id).inks, pixel: 1.5)
                    Text(LiteTools.name(tool.id)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: "\(Format.tokens(tool.tokens.total, locale: locale)) · \(Format.duration(tool.activeS, hour: L("h"), minute: L("m")))")
                        .readout().lineLimit(1)
                    Text(cost(tool)).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(Ink.text)
                        .lineLimit(1).frame(minWidth: 62, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if !board.unpriced.isEmpty {
                Text(L("No price yet for \(board.unpriced.joined(separator: ", ")); counted as tokens only."))
                    .font(.system(size: 10.5)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
            }
        })
    }

    private func cost(_ tool: Snapshot.ProviderTotal) -> String {
        if tool.cost == 0 && tool.unpricedTokens > 0 { return "–" }
        return Format.money(tool.cost, in: currency, locale: locale) + (tool.unpricedTokens > 0 ? "+" : "")
    }
}

/// The sessions seen lately, those at work first.
struct SessionsTile: View {
    let sessions: [LiveSession]
    let now: Date
    @State private var showsAll = false
    private static let few = 3

    var body: some View {
        let sorted = sessions.sorted { ($0.isWorking ? 1 : 0, $0.lastEventAt) > ($1.isWorking ? 1 : 0, $1.lastEventAt) }
        Tile(title: L("Sessions"), trailing: { Text(verbatim: "\(sessions.count)").readout() }, content: {
            ForEach(Array(sorted.prefix(showsAll ? sorted.count : Self.few).enumerated()), id: \.offset) { row($0.element) }
            if sorted.count > Self.few {
                Button(showsAll ? L("Show fewer") : L("\(String(sorted.count - Self.few)) more")) { showsAll.toggle() }
                    .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.sun)
            }
        })
    }

    private func row(_ session: LiveSession) -> some View {
        let from = session.isWorking ? session.startedAt : session.lastEventAt
        let time = Format.duration(Int64(max(0, now.timeIntervalSince(from))), hour: L("h"), minute: L("m"))
        let color = LiteTools.color(session.provider)
        return HStack(spacing: 8) {
            Rectangle().fill(color.opacity(session.isWorking ? 1 : 0.4)).frame(width: Slab.dot, height: Slab.dot)
                .shadow(color: color.opacity(session.isWorking ? 0.9 : 0), radius: 3)
            Text(verbatim: session.project).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Ink.text)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 6)
            Text(verbatim: session.clientName ?? LiteTools.shortName(session.provider)).readout().lineLimit(1)
            Text(session.isWorking ? time : L("idle \(time)")).font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(session.isWorking ? Ink.text : Ink.second).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Badges the logs have earned; the others stay dark.
struct BadgesTile: View {
    let badges: [Score.Badge]
    @State private var pointed: String?

    var body: some View {
        let earned = badges.count { $0.earned }
        Tile(title: L("Badges"), trailing: {
            Text(pointed.map(Score.title) ?? "\(earned)/\(badges.count)").readout().lineLimit(1)
        }, content: {
            HStack(spacing: 0) {
                ForEach(badges) { badge in
                    PixelArtView(art: badge.art, pixel: 3, gap: 0.5, lit: badge.earned)
                        .frame(maxWidth: .infinity, minHeight: 22)
                        .contentShape(Rectangle())
                        .onHover { pointed = $0 ? badge.id : (pointed == badge.id ? nil : pointed) }
                        .help(Score.title(badge.id))
                        .accessibilityElement()
                        .accessibilityLabel(badge.earned ? L("\(Score.title(badge.id)), earned") : L("\(Score.title(badge.id)), not yet"))
                }
            }
        })
    }
}
