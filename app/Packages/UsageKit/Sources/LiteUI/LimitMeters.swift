import SwiftUI
import UsageCore

/// The limits at the top of the screen: a meter for each window, a column for each tool. The tool's
/// character stands under its column.
struct LimitMeters: View {
    let limits: [LiteBoard.ToolLimit]

    var body: some View {
        // On the bottom line, so that a tool with a weekly limit alone has it beside the others'.
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(limits) { limit in
                VStack(spacing: 8) {
                    if limit.windows.isEmpty {
                        LimitMeter(tool: limit.id, name: "", used: nil, text: limit.isClear ? "OK" : "--", isClear: limit.isClear)
                    } else {
                        ForEach(limit.windows.prefix(2)) { card in
                            let used = LiteBoard.ToolLimit.isRefuted(card) ? nil : card.usedPercent
                            LimitMeter(tool: limit.id, name: WindowName.short(card), used: used,
                                       text: used.map { (card.source == .estimate ? "~" : "") + "\(Int($0.rounded()))%" } ?? "--")
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(verbatim: LiteTools.name(limit.id) + ", " + reading(limit)))
                .help(LiteTools.name(limit.id))
            }
        }
    }

    private func reading(_ limit: LiteBoard.ToolLimit) -> String {
        if limit.windows.isEmpty { return limit.isClear ? L("No limit hit in the logs") : L("No reading in the logs yet") }
        return limit.windows.prefix(2).map { card in
            let value = LiteBoard.ToolLimit.isRefuted(card) ? L("limit unknown") : "\(Int(card.usedPercent.rounded()))%"
            return "\(WindowName.short(card)): \(value)"
        }.joined(separator: ", ")
    }
}

/// One window: its name, how much of it is used and a strip of cells.
private struct LimitMeter: View {
    let tool: String
    let name: String
    let used: Double?
    let text: String
    var isClear = false
    private static let cells = 15
    private static let pitch: CGFloat = 7

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Rectangle().fill(LiteTools.color(tool)).frame(width: Slab.dot, height: Slab.dot)
                Text(name).readout().lineLimit(1)
                Spacer(minLength: 2)
                PixelText(text: text, pixel: 1.9, color: ink)
            }
            .frame(height: 14)
            Canvas { context, _ in
                let lit = isClear ? Self.cells : used.map { min(Int(($0 / 100 * Double(Self.cells)).rounded(.up)), Self.cells) } ?? 0
                for i in 0..<Self.cells {
                    context.fill(Path(CGRect(x: CGFloat(i) * Self.pitch, y: 0, width: 5, height: 7)), with: .color(i < lit ? bar : Ink.off))
                }
            }
            .frame(width: CGFloat(Self.cells) * Self.pitch - 2, height: 7)
        }
        .frame(width: CGFloat(Self.cells) * Self.pitch - 2)
    }

    private var ink: Color {
        guard let used else { return isClear ? Ink.mint : Ink.engraved }
        return used >= 90 ? Ink.warn : used >= 70 ? Ink.sun : Ink.text
    }

    private var bar: Color { (used ?? 0) >= 90 ? Ink.warn : LiteTools.color(tool) }
}

/// Under the screen, a column for each tool: when its fuller window starts over, or where its
/// estimate comes from.
struct LimitNotes: View {
    let limits: [LiteBoard.ToolLimit]
    @Bindable var prefs: LitePreferences
    let now: Date
    /// Asks for the file with Claude Code's measured limits; nil once it is open.
    let readClaudeLimits: (() -> Void)?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(limits) { limit in
                HStack(spacing: 5) {
                    Rectangle().fill(LiteTools.color(limit.id)).frame(width: Slab.dot, height: Slab.dot)
                    note(limit)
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
