import SwiftUI
import UsageCore

/// One period in detail: cost and spend chart, every tool with its tokens and time, projects, the
/// recent sessions, and export.
struct AITab: View {
    let store: UsageStore
    let prefs: Preferences
    let export: (String) -> Void
    @State private var period = "month"

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            HStack {
                SandPicker(selection: $period, options: Snapshot.periodIDs.map { ($0, periodName($0)) }).frame(width: 380)
                Spacer()
                Button(L("Export CSV…"), systemImage: "tablecells") { export("csv") }
                Button(L("Export JSON…"), systemImage: "curlybraces") { export("json") }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            if let snapshot = store.snapshot, let p = snapshot.periods[period] {
                HStack(alignment: .top, spacing: Theme.gap) {
                    Summary(period: p, budget: 0, scanning: store.isScanning, progress: snapshot.scan.progress)
                        .frame(width: 340)
                    UsageChart(bars: ChartSeries.bars(for: period, daily: snapshot.daily), period: period)
                }
                ProvidersTable(period: p)
                HStack(alignment: .top, spacing: Theme.gap) {
                    if !p.projects.isEmpty { ProjectsTile(projects: p.projects) }
                    RecentSessionsTile(sessions: snapshot.recent)
                }
            } else {
                Placeholder(scanning: true, problem: store.problems["core"])
            }
        }
    }
}

private struct ProvidersTable: View {
    let period: Snapshot.Period
    @Environment(\.currency) private var currency

    var body: some View {
        Tile(icon: "chart.bar.xaxis", title: L("Tools"), chip: L("\(period.sessions) sessions")) {
            if period.byProvider.isEmpty {
                Text(L("Nothing in this period.")).font(Theme.caption).foregroundStyle(Dot.ink2)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 9) {
                    GridRow {
                        ForEach([L("Tool"), L("Cost"), L("Tokens"), L("Input"), L("Output"), L("Cache"), L("Active"),
                                 L("Sessions"), L("Top model"), L("Share")], id: \.self) { Text(verbatim: $0) }
                    }
                    .font(Dot.small).foregroundStyle(Dot.ink2)
                    ForEach(period.byProvider, id: \.id) { row in
                        GridRow {
                            HStack(spacing: 6) {
                                Circle().fill(Theme.providerColor(row.id)).frame(width: 6, height: 6)
                                Text(verbatim: Theme.providerName(row.id))
                            }
                            Text(verbatim: row.cost > 0 || row.unpricedTokens == 0 ? Format.money(row.cost, in: currency) : "—")
                            Text(verbatim: Format.tokens(row.tokens.total))
                            Text(verbatim: Format.tokens(row.tokens.input))
                            Text(verbatim: Format.tokens(row.tokens.output))
                            Text(verbatim: Format.tokens(row.tokens.cacheRead + row.tokens.cacheWrite))
                            Text(verbatim: Format.duration(row.activeS))
                            Text(verbatim: String(row.sessions))
                            Text(verbatim: row.topModel ?? "—").lineLimit(1)
                            ShareBar(percent: row.share * 100, color: Theme.providerColor(row.id)).frame(width: 90)
                        }
                        .font(Dot.rowValue)
                    }
                }
            }
        }
    }
}

/// The last sessions from the ledger: tool, project, model, when, how long, tokens and cost. Names and
/// counters only; no prompt text.
private struct RecentSessionsTile: View {
    let sessions: [Snapshot.RecentSession]
    @Environment(\.currency) private var currency

    var body: some View {
        Tile(icon: "clock.arrow.circlepath", title: L("Recent sessions"), chip: sessions.isEmpty ? nil : String(sessions.count)) {
            if sessions.isEmpty {
                Text(L("No sessions in the last days.")).font(Theme.caption).foregroundStyle(Dot.ink2)
            } else {
                VStack(spacing: 8) {
                    ForEach(sessions.prefix(12)) { s in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.providerColor(s.provider)).frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: s.project ?? Theme.providerName(s.provider)).font(Dot.row).lineLimit(1)
                                Text(verbatim: subtitle(s)).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(verbatim: s.cost > 0 ? Format.money(s.cost, in: currency) : "—").font(Dot.rowValue)
                                Text(verbatim: Format.tokens(s.tokens)).font(Dot.small).foregroundStyle(Dot.ink2)
                            }
                        }
                    }
                }
            }
        }
    }

    private func subtitle(_ s: Snapshot.RecentSession) -> String {
        let when = s.startedAt.formatted(.dateTime.weekday(.abbreviated).hour().minute())
        let length = Format.duration(Int64(max(s.lastAt.timeIntervalSince(s.startedAt), 0)))
        return [s.model, when, length].compactMap { $0 }.joined(separator: " · ")
    }
}
