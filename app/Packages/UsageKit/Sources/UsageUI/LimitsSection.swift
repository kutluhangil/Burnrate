import SwiftUI
import UsageCore

/// Subscription limits: a "Limits" title on the sand, then one small tile per window with how
/// much is used and when it starts over.
struct LimitsSection: View {
    let report: QuotaReport

    static func hasContent(_ report: QuotaReport) -> Bool {
        report.providers.contains { !visibleWindows($0).isEmpty || isProblem($0) }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: Dot.gap) {
                Text(L("Limits")).font(Dot.label).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Dot.gap), GridItem(.flexible())], spacing: Dot.gap) {
                    ForEach(windows, id: \.key) { item in
                        WindowTile(provider: item.provider, window: item.window, now: context.date)
                    }
                }
                ForEach(report.providers.filter(Self.isProblem), id: \.id) { p in
                    Text(verbatim: "\(Theme.providerName(p.id)): \(Self.problem(p))")
                        .font(Dot.small).foregroundStyle(Dot.sandInk2).padding(.horizontal, 4)
                }
            }
        }
    }

    private struct Item {
        let key: String
        let provider: QuotaReport.Provider
        let window: QuotaReport.Window
    }

    private var windows: [Item] {
        report.providers.flatMap { p in visibleWindows(p).map { Item(key: p.id + "/" + $0.id, provider: p, window: $0) } }
    }

    private static func isProblem(_ p: QuotaReport.Provider) -> Bool {
        visibleWindows(p).isEmpty && p.state != "missing" && p.state != "ok"
    }

    static func problem(_ p: QuotaReport.Provider) -> String {
        switch p.state {
        case "expired": L("sign-in expired; using the tool renews it")
        case "limited": L("asked to wait; trying again later")
        default: p.error ?? L("could not be read")
        }
    }
}

/// Windows worth showing: used at all, or with a reset time.
private func visibleWindows(_ p: QuotaReport.Provider) -> [QuotaReport.Window] {
    p.windows.filter { $0.usedPercent > 0 || $0.resetsAt != nil }
}

private struct WindowTile: View {
    let provider: QuotaReport.Provider
    let window: QuotaReport.Window
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DotLabel(text: Theme.providerName(provider.id), dot: Theme.providerColor(provider.id), trailing: name)
            DotMatrixText(text: "\(Int(window.usedPercent.rounded()))%", dot: 3,
                          color: window.usedPercent >= 90 ? Theme.over : Dot.ink)
                .padding(.top, 10).padding(.bottom, 9)
            DrawIn { TickSlider(fraction: window.usedPercent / 100, progress: $0) }
            Text(verbatim: window.resetsAt.map { Self.resetText($0, now: now) } ?? (provider.plan?.capitalized ?? " "))
                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
                .padding(.top, 6)
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
        .help(provider.state == "ok" ? "" : LimitsSection.problem(provider))
    }

    /// Short window names that fit beside the tool's name.
    private var name: String {
        switch window.id {
        case "session", "gemini-5h", "3p-5h": L("5 h")
        case "weekly", "gemini-weekly", "3p-weekly": L("7 d")
        case "weekly_opus": L("Opus 7 d")
        case "weekly_sonnet": L("Sonnet 7 d")
        case "monthly": L("30 d")
        default: window.label
        }
    }

    /// "resets in 2h 10m", or the day when it is more than two days away.
    static func resetText(_ reset: Date, now: Date) -> String {
        let s = reset.timeIntervalSince(now)
        if s <= 0 { return L("resetting") }
        if s > 2 * 86400 { return L("resets \(reset.formatted(.dateTime.weekday(.abbreviated).day()))") }
        return L("resets in \(Format.duration(Int64(s), hour: L("h"), minute: L("m")))")
    }
}
