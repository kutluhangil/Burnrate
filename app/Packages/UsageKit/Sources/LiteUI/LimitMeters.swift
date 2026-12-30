import SwiftUI
import UsageCore

/// A tool's two limits in the corner of the strip.
struct LimitReadout: View {
    let limit: LiteBoard.ToolLimit

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 4, verticalSpacing: 0) {
            if limit.windows.isEmpty {
                Text(L("limit")).foregroundStyle(Ink.second)
                Text(verbatim: limit.isClear ? "OK" : "--").foregroundStyle(limit.isClear ? LiteTools.color(limit.id) : Ink.second)
            } else {
                ForEach(limit.windows.prefix(2)) { card in
                    let used = LiteBoard.ToolLimit.isRefuted(card) ? nil : card.usedPercent
                    GridRow {
                        Text(WindowName.strip(card)).foregroundStyle(Ink.second)
                        Text(verbatim: used.map { (card.source == .estimate ? "~" : "") + "\(Int($0.rounded()))%" } ?? "--").foregroundStyle(ink(used))
                    }
                }
            }
        }
        .font(.system(size: 9.5, design: .monospaced))
        .lineLimit(1)
        .fixedSize()
    }

    private func ink(_ used: Double?) -> Color {
        guard let used else { return Ink.second }
        return used >= LimitWarning.level ? Color(rgb: 0xF0806A) : used >= 70 ? Ink.sun : Ink.text
    }
}

extension LiteBoard.ToolLimit {
    var spoken: String {
        if windows.isEmpty { return isClear ? L("No limit hit in the logs") : L("No reading in the logs yet") }
        return windows.prefix(2).map { card in
            "\(WindowName.short(card)): " + (Self.isRefuted(card) ? L("limit unknown") : "\(Int(card.usedPercent.rounded()))%")
        }.joined(separator: ", ")
    }
}

/// Under the screen, a column for each corner of the arena: when the tool's fuller window starts
/// over, or where its estimate comes from.
struct LimitNotes: View {
    let limits: [LiteBoard.ToolLimit]
    @Bindable var prefs: LitePreferences
    let now: Date
    /// Asks for the file with Claude Code's measured limits; nil once it is open.
    let readClaudeLimits: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Standings.cast(limits.map(\.id)), id: \.self) { tool in
                HStack(spacing: 5) {
                    if let limit = limits.first(where: { $0.id == tool }) {
                        Rectangle().fill(LiteTools.color(tool)).frame(width: Slab.dot, height: Slab.dot)
                        note(limit)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 14)
    }

    @ViewBuilder private func note(_ limit: LiteBoard.ToolLimit) -> some View {
        if limit.canEstimate {
            planMenu(limit.id, help: L("The logs hold no limits for this tool. Its plan and your own usage give an estimate.")) {
                Text(canRead(limit.id) ? L("Show limits") : L("Choose plan"))
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.sun)
            }
        } else if limit.windows.isEmpty {
            Text(limit.isClear ? L("no limit hit") : L("no reading yet")).readout().lineLimit(1)
                .help(limit.isClear ? L("No limit hit in the logs") : L("No reading in the logs yet"))
        } else if limit.isEstimate {
            let isUnknown = limit.tightest == nil
            planMenu(limit.id, help: isUnknown
                ? L("You used more than this plan is thought to hold, so there is nothing to compare with. Click to change the plan.")
                : L("The logs hold no limits for this tool. Its plan and your own usage give an estimate.")) {
                    Text(isUnknown ? L("limit unknown") : L("estimate")).readout()
            }
        } else if let card = limit.tightest, let reset = card.resetsAt, reset > now {
            Text(verbatim: "\(WindowName.short(card)) ↻ \(resetText(reset))").readout().lineLimit(1)
                .help(resets(limit))
        } else {
            Text(L("measured")).readout()
        }
    }

    private func canRead(_ provider: String) -> Bool { provider == "claude" && readClaudeLimits != nil }

    private func planMenu(_ provider: String, help: String, @ViewBuilder label: () -> some View) -> some View {
        Menu {
            if canRead(provider), let readClaudeLimits {
                Button(L("Read the real limits…"), action: readClaudeLimits)
                Divider()
            }
            PlanPicker(provider: provider, prefs: prefs).pickerStyle(.inline)
        } label: {
            label().contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
    }

    /// Every window's reset, a line each.
    private func resets(_ limit: LiteBoard.ToolLimit) -> String {
        limit.windows.compactMap { card in
            card.resetsAt.map { reset in
                let date = reset.formatted(.dateTime.month().day().hour().minute().locale(locale))
                return "\(WindowName.short(card)): " + L("Resets \(date)")
            }
        }.joined(separator: "\n")
    }

    /// "6h 53m" within a day, "Tue 29" beyond it.
    private func resetText(_ reset: Date) -> String {
        let left = reset.timeIntervalSince(now)
        return left < 86400 ? Format.duration(Int64(left), hour: L("h"), minute: L("m"))
            : reset.formatted(.dateTime.weekday(.abbreviated).day().locale(locale))
    }
}

private enum WindowName {
    /// Two letters for the strip.
    static func strip(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("5h")
        case "weekly": L("7d")
        case "monthly": L("mo")
        default: String(card.label.prefix(3))
        }
    }

    static func short(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("5 h")
        case "weekly": L("7 d")
        case "monthly": L("Month")
        default: card.label
        }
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
