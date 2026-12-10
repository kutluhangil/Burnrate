import SwiftUI
import UsageCore

/// One tool's page in the panel: a verdict on its limits, a gauge per window with where even pace
/// would be, today / this window / 30 days, the last 30 days of spend, the windows before this one
/// and its recent sessions.
struct ProviderPage: View {
    let provider: String
    let snapshot: Snapshot
    /// This tool's limit cards, best source per window.
    let cards: [LimitCard]
    let working: LiveSession?
    var problem: QuotaReport.Provider?
    var openSettings: () -> Void = {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: Dot.gap) {
                ProviderHero(provider: provider, cards: cards, working: working, now: now)
                if cards.isEmpty {
                    LimitHelp(provider: provider, problem: problem, openSettings: openSettings)
                }
                ForEach(windows) { WindowGauge(card: $0, now: now) }
                if !models.isEmpty { ModelLimits(cards: models, now: now) }
                ProviderTotals(provider: provider, snapshot: snapshot, window: history)
                ProviderSpend(provider: provider, daily: snapshot.daily, now: now)
                if let history { WindowHistory(card: history, now: now) }
                let sessions = snapshot.recent.filter { $0.provider == provider }.prefix(3)
                if !sessions.isEmpty { ProviderSessions(sessions: Array(sessions), now: now) }
            }
        }
    }

    /// Windows with a length; per-model exhaustions are listed together instead.
    private var windows: [LimitCard] { cards.filter { !$0.window.hasPrefix("model:") } }
    private var models: [LimitCard] { cards.filter { $0.window.hasPrefix("model:") } }

    /// The longest window that knows what it spent: the weekly one, usually.
    private var history: LimitCard? {
        windows.filter { !$0.spend.isEmpty }.max { ($0.minutes ?? 0) < ($1.minutes ?? 0) }
    }
}

// MARK: Verdict

/// One sentence on a tool's limits, worst first: a limit reached, one heading to run out before its
/// reset, then how much the tightest reading leaves.
enum ProviderVerdict {
    enum Tone { case calm, warn, out, quiet }

    static func of(_ cards: [LimitCard], now: Date) -> (text: String, tone: Tone) {
        let readings = cards.filter(\.isReading)
        if let full = readings.filter({ $0.usedPercent >= 100 }).max(by: { ($0.resetsAt ?? now) < ($1.resetsAt ?? now) }) {
            guard let back = full.resetsAt else { return (L("Limit reached"), .out) }
            return (L("Limit reached · back \(LimitText.when(back, now: now))"), .out)
        }
        let running = readings.compactMap { c in LimitText.runsOut(c, now: now).map { (c, $0) } }
        if let (card, end) = running.min(by: { $0.1 < $1.1 }) {
            return (L("\(LimitText.windowTitle(card)) runs out ~\(LimitText.when(end, now: now))"), .warn)
        }
        if let tight = LimitBoard.tightest(readings) {
            let left = String(Int((100 - tight.usedPercent).rounded()))
            return tight.pace == nil && tight.usedPercent < 50
                ? (L("\(left)% left · plenty of room"), .calm)
                : (L("\(left)% left · lasts to the reset"), .calm)
        }
        return cards.isEmpty ? (L("No limit reading yet"), .quiet) : (L("Estimates only"), .quiet)
    }

    static func color(_ tone: Tone) -> Color {
        switch tone {
        case .calm: Dot.ink
        case .warn: Dot.orange
        case .out: Dot.over
        case .quiet: Dot.ink2
        }
    }
}

private struct ProviderHero: View {
    let provider: String
    let cards: [LimitCard]
    let working: LiveSession?
    let now: Date

    var body: some View {
        let verdict = ProviderVerdict.of(cards, now: now)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Circle().fill(Theme.providerColor(provider)).frame(width: 8, height: 8)
                    .shadow(color: Theme.providerColor(provider).opacity(0.8), radius: 4)
                Text(verbatim: Theme.providerName(provider)).font(Dot.title)
                if let plan { Chip(text: plan) }
                Spacer(minLength: 4)
                if let updated {
                    Label(updated.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)), systemImage: "clock")
                        .labelStyle(.titleAndIcon)
                        .font(Dot.small)
                        .foregroundStyle(Dot.ink2)
                        .lineLimit(1)
                }
            }
            Text(verbatim: verdict.text)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(ProviderVerdict.color(verdict.tone))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            if let working {
                HStack(spacing: 6) {
                    Image(systemName: "waveform").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.providerColor(provider))
                        .symbolEffect(.variableColor.iterative, options: .repeating)
                    Text(verbatim: L("Working now") + " · " + working.project + " · "
                        + Format.duration(Int64(now.timeIntervalSince(working.startedAt)), hour: L("h"), minute: L("m")))
                        .lineLimit(1).truncationMode(.middle)
                }
                .font(Dot.small)
                .foregroundStyle(Dot.ink2)
            }
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
        .accessibilityElement(children: .combine)
    }

    private var plan: String? {
        cards.compactMap(\.plan).first.map { PlanCatalog.label(provider: provider, plan: $0) ?? $0.capitalized }
    }

    private var updated: Date? { cards.compactMap(\.observedAt).max() }
}

// MARK: Windows

/// One limit window: what is left in dot numerals, a track with the used part lit and a mark where
/// even pace would be by now, and how far ahead of or behind that pace it runs.
private struct WindowGauge: View {
    let card: LimitCard
    let now: Date

    var body: some View {
        let left = max(100 - card.usedPercent, 0)
        let elapsed = card.isReading ? card.elapsed(at: now) : nil
        VStack(alignment: .leading, spacing: 0) {
            DotLabel(text: LimitText.windowTitle(card), trailing: card.resetsAt.map { LimitText.reset($0, now: now) })
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                DotMatrixText(text: (card.source == .estimate ? "~" : "") + "\(Int(left.rounded()))%", dot: 4, color: color(left))
                Text(L("left")).font(Dot.label).foregroundStyle(Dot.ink2)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(L("\(String(Int(card.usedPercent.rounded())))% used"))
                    if let elapsed {
                        Text(L("\(String(Int((elapsed * 100).rounded())))% of the time"))
                    }
                }
                .font(Dot.small)
                .foregroundStyle(Dot.ink2)
            }
            .padding(.top, 10).padding(.bottom, 9)
            DrawIn { PaceTrack(used: card.usedPercent / 100, elapsed: elapsed, mark: Theme.providerColor(card.provider), progress: $0) }
            HStack(spacing: 4) {
                if let end = LimitText.runsOut(card, now: now) {
                    Text(L("runs out ~\(LimitText.when(end, now: now)) at this speed")).foregroundStyle(Theme.over)
                } else {
                    if let gap = LimitText.paceGap(card, now: now) {
                        Text(verbatim: gap.text).foregroundStyle(gap.warn ? Dot.orange : Dot.ink2)
                    }
                    if let pace = card.pace, card.isReading, card.elapsed(at: now) != nil {
                        Text(verbatim: "· " + LimitText.pace(pace, now: now)).foregroundStyle(LimitText.riskColor(pace.risk))
                    }
                }
                Spacer(minLength: 2)
                if let badge = LimitText.badge(card.source) { Chip(text: badge) }
            }
            .font(Dot.small)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.top, 7)
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
        .help(LimitText.sourceNote(card.source))
        .accessibilityElement(children: .combine)
    }

    private func color(_ left: Double) -> Color {
        if card.source == .stale { return Dot.ink2 }
        return left <= 10 ? Theme.over : left <= 25 ? Dot.orange : Dot.ink
    }
}

/// Ticks lit up to the used part, the last one tall; a tick in the tool's colour marks where even
/// pace would be by now.
private struct PaceTrack: View, @preconcurrency Animatable {
    let used: Double
    let elapsed: Double?
    let mark: Color
    var ticks = 44
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let step = (size.width - 2) / CGFloat(ticks - 1)
            let lit = Int((min(max(used, 0), 1) * progress * Double(ticks - 1)).rounded())
            let even = elapsed.map { Int(($0 * progress * Double(ticks - 1)).rounded()) }
            for i in 0..<ticks {
                let isEven = i == even
                let isEnd = i == lit && used > 0
                let h: CGFloat = isEven || isEnd ? size.height : size.height * 0.5
                let rect = CGRect(x: CGFloat(i) * step, y: (size.height - h) / 2, width: 2, height: h)
                let color: Color = isEven ? mark : (used >= 1 && i <= lit ? Dot.over : Dot.ink)
                let alpha = isEven || isEnd ? 1 : (i < lit ? 0.85 : 0.18)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color.opacity(alpha)))
            }
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// Antigravity's per-model limits: the models that ran out and when they come back.
private struct ModelLimits: View {
    let cards: [LimitCard]
    let now: Date

    var body: some View {
        Tile(icon: "cpu", title: L("Models"), chip: L("\(String(cards.count)) limited")) {
            VStack(spacing: 7) {
                ForEach(cards) { card in
                    HStack(spacing: 8) {
                        Circle().fill(card.usedPercent >= 100 ? Theme.over : Dot.orange).frame(width: 5, height: 5)
                        Text(verbatim: LimitText.windowName(card)).font(Dot.row).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(verbatim: status(card)).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
                    }
                }
            }
        }
    }

    private func status(_ card: LimitCard) -> String {
        let back = card.resetsAt.map { L("back \(LimitText.when($0, now: now))") }
        if card.usedPercent >= 100 { return [L("out"), back].compactMap { $0 }.joined(separator: " · ") }
        return L("\(String(Int((100 - card.usedPercent).rounded())))% left")
    }
}

/// What to do when a tool has no limit reading yet.
private struct LimitHelp: View {
    let provider: String
    let problem: QuotaReport.Provider?
    let openSettings: () -> Void

    var body: some View {
        Tile(icon: "gauge.with.dots.needle.33percent", title: L("Limits")) {
            VStack(alignment: .leading, spacing: 9) {
                Text(verbatim: hint).font(Dot.row).foregroundStyle(Dot.ink).fixedSize(horizontal: false, vertical: true)
                if let problem {
                    Text(verbatim: LimitsSection.problem(problem)).font(Dot.small).foregroundStyle(Dot.orange)
                }
                Button(action: openSettings) {
                    Label(L("Open Settings"), systemImage: "gearshape").font(Dot.small)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Color.white.opacity(0.12), in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var hint: String {
        switch provider {
        // swiftlint:disable:next line_length
        case "claude": L("Allow Burnrate's status line in Settings: Claude Code then hands over its session and weekly limits after every reply.")
        case "codex": L("Codex writes its limits into its logs after each turn. Live quota in Settings asks ChatGPT directly.")
        default: L("Antigravity reports a limit only when a model runs out. Live quota in Settings asks it directly.")
        }
    }
}

// MARK: Words

extension LimitText {
    /// "Session", "Weekly", "Opus weekly"…; Antigravity's model groups keep their own names, as
    /// each group has a session and a week of its own.
    static func windowTitle(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("Session")
        case "weekly": L("Weekly")
        case "weekly_opus": L("Opus weekly")
        case "weekly_sonnet": L("Sonnet weekly")
        case "monthly": L("Monthly")
        default: card.window.hasPrefix("model:") ? windowName(card) : card.label
        }
    }

    /// "This session", "This week", "This month", or "This window".
    static func thisWindow(_ card: LimitCard) -> String {
        switch card.minutes {
        case 300: L("This session")
        case 10080: L("This week")
        case 43200: L("This month")
        default: L("This window")
        }
    }

    /// A time today, or the weekday and time further out.
    static func when(_ date: Date, now: Date) -> String {
        Calendar.current.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    /// When a reading's pace runs it out before its reset; nil when it lasts, or the moment has passed.
    static func runsOut(_ card: LimitCard, now: Date) -> Date? {
        guard card.isReading, card.usedPercent < 100, let end = card.pace?.exhaustsAt, end > now else { return nil }
        if let reset = card.resetsAt, end >= reset || reset <= now { return nil }
        return end
    }

    /// How far the used part runs ahead of the time gone ("12% ahead of pace"), or behind it.
    /// Only for readings of a window whose length and reset are known.
    static func paceGap(_ card: LimitCard, now: Date) -> (text: String, warn: Bool)? {
        guard card.isReading, let elapsed = card.elapsed(at: now) else { return nil }
        let gap = card.usedPercent - elapsed * 100
        let n = String(Int(abs(gap).rounded()))
        if abs(gap) < 3 { return (L("on pace"), false) }
        return gap > 0 ? (L("\(n)% ahead of pace"), gap >= 10) : (L("\(n)% in reserve"), false)
    }
}
