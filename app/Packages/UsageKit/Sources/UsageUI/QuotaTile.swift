import SwiftUI
import UsageCore

/// Subscription limits per tool: how much of each window is used and when it starts over.
struct QuotaTile: View {
    let report: QuotaReport

    var body: some View {
        Tile(icon: "gauge.with.dots.needle.67percent", title: L("Limits"), style: .coral) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(shown, id: \.id) { p in
                        ProviderQuota(provider: p, now: context.date)
                    }
                    ForEach(problems, id: \.id) { p in
                        Text(verbatim: "\(Theme.providerName(p.id)): \(Self.problem(p))")
                            .font(Theme.small).foregroundStyle(Theme.tertiary)
                    }
                }
            }
        }
    }

    private var shown: [QuotaReport.Provider] { report.providers.filter { !visibleWindows($0).isEmpty } }
    private var problems: [QuotaReport.Provider] {
        report.providers.filter { visibleWindows($0).isEmpty && $0.state != "missing" && $0.state != "ok" }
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

private struct ProviderQuota: View {
    let provider: QuotaReport.Provider
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle().fill(Theme.providerColor(provider.id)).frame(width: 7, height: 7)
                Text(verbatim: Theme.providerName(provider.id)).font(Theme.row)
                if let plan = provider.plan, !plan.isEmpty { Chip(text: plan.capitalized) }
                if provider.state != "ok" {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 9)).foregroundStyle(Theme.tertiary)
                        .help(QuotaTile.problem(provider))
                }
                Spacer()
            }
            ForEach(visibleWindows(provider), id: \.id) { w in
                WindowRow(window: w, color: Theme.providerColor(provider.id), now: now)
            }
        }
    }
}

private struct WindowRow: View {
    let window: QuotaReport.Window
    let color: Color
    let now: Date
    @State private var filled = false

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                Text(verbatim: name).font(Theme.small).foregroundStyle(Theme.secondary)
                Spacer(minLength: 4)
                if let reset = window.resetsAt {
                    Text(verbatim: Self.resetText(reset, now: now)).font(Theme.small).foregroundStyle(Theme.tertiary)
                }
                Text(verbatim: "\(Int(window.usedPercent.rounded()))%")
                    .font(Theme.rowValue)
                    .foregroundStyle(window.usedPercent >= 90 ? Theme.over : Theme.ink)
                    .frame(width: 38, alignment: .trailing)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule().fill(window.usedPercent >= 90 ? Theme.over : color)
                        .frame(width: filled ? max(3, geo.size.width * window.usedPercent / 100) : 3)
                }
            }
            .frame(height: 3)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(200))
            withAnimation(.smooth(duration: 0.7)) { filled = true }
        }
    }

    private var name: String {
        switch window.id {
        case "session": L("5-hour session")
        case "weekly": L("Week")
        case "weekly_opus": L("Week, Opus")
        case "weekly_sonnet": L("Week, Sonnet")
        case "monthly": L("Month")
        case "gemini-5h": L("Gemini, 5 hours")
        case "gemini-weekly": L("Gemini, week")
        case "3p-5h": L("Claude and GPT, 5 hours")
        case "3p-weekly": L("Claude and GPT, week")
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
