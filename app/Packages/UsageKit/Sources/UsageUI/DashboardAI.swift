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
                    Summary(period: p, budget: 0, scanning: store.isScanning, progress: snapshot.scan.progress, stretch: true)
                        .frame(width: 340)
                    UsageChart(bars: ChartSeries.bars(for: period, daily: snapshot.daily), period: period,
                               barHeight: 64, stretch: true)
                }
                .fixedSize(horizontal: false, vertical: true)
                ProvidersTable(period: p)
                HStack(alignment: .top, spacing: Theme.gap) {
                    if !p.projects.isEmpty {
                        ProjectsTile(projects: p.projects, limit: 10, stretch: true)
                    }
                    RecentSessionsTile(sessions: snapshot.recent)
                }
                .fixedSize(horizontal: false, vertical: true)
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
                Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 10) {
                    GridRow {
                        ForEach(Self.columns, id: \.title) { column in
                            Text(verbatim: column.title).gridColumnAlignment(column.alignment)
                        }
                    }
                    .font(Dot.small).foregroundStyle(Dot.ink2)
                    Divider().overlay(Dot.hairline).gridCellUnsizedAxes(.horizontal)
                    ForEach(period.byProvider, id: \.id) { row in
                        GridRow {
                            HStack(spacing: 6) {
                                ProviderLogo(provider: row.id, size: 13)
                                Text(verbatim: Theme.providerName(row.id))
                            }
                            Text(verbatim: row.cost > 0 || row.unpricedTokens == 0 ? Format.money(row.cost, in: currency) : "—")
                            Text(verbatim: Format.tokens(row.tokens.total))
                            Text(verbatim: Format.tokens(row.tokens.input)).foregroundStyle(Dot.ink2)
                            Text(verbatim: Format.tokens(row.tokens.output)).foregroundStyle(Dot.ink2)
                            Text(verbatim: Format.tokens(row.tokens.cacheRead + row.tokens.cacheWrite)).foregroundStyle(Dot.ink2)
                            Text(verbatim: Format.duration(row.activeS))
                            Text(verbatim: String(row.sessions))
                            Text(verbatim: row.topModel ?? "—").lineLimit(1).truncationMode(.middle)
                            HStack(spacing: 8) {
                                ShareBar(percent: row.share * 100, color: Theme.providerColor(row.id))
                                Text(verbatim: "\(Int((row.share * 100).rounded()))%")
                                    .foregroundStyle(Dot.ink2).lineLimit(1).fixedSize().frame(minWidth: 40, alignment: .trailing)
                            }
                            .frame(minWidth: 120, maxWidth: .infinity)
                        }
                        .font(Dot.rowValue.monospacedDigit())
                    }
                }
            }
        }
    }

    private struct Column {
        let title: String
        let alignment: HorizontalAlignment
    }

    private static var columns: [Column] {
        [Column(title: L("Tool"), alignment: .leading), Column(title: L("Cost"), alignment: .trailing),
         Column(title: L("Tokens"), alignment: .trailing), Column(title: L("Input"), alignment: .trailing),
         Column(title: L("Output"), alignment: .trailing), Column(title: L("Cache"), alignment: .trailing),
         Column(title: L("Active"), alignment: .trailing), Column(title: L("Sessions"), alignment: .trailing),
         Column(title: L("Top model"), alignment: .leading), Column(title: L("Share"), alignment: .leading)]
    }
}

/// The last sessions from the ledger: tool, project, model, when, how long, tokens and cost. Names and
/// counters only; no prompt text.
private struct RecentSessionsTile: View {
    let sessions: [Snapshot.RecentSession]
    @Environment(\.currency) private var currency

    var body: some View {
        Tile(icon: "clock.arrow.circlepath", title: L("Recent sessions"), chip: sessions.isEmpty ? nil : String(sessions.count),
             stretch: true) {
            if sessions.isEmpty {
                Text(L("No sessions in the last days.")).font(Theme.caption).foregroundStyle(Dot.ink2)
            } else {
                VStack(spacing: 9) {
                    ForEach(sessions.prefix(8)) { s in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.providerColor(s.provider)).frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: s.project.map(Theme.projectName) ?? Theme.providerName(s.provider))
                                    .font(Dot.row).lineLimit(1)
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
