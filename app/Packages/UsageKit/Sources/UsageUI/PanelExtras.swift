import DotKit
import SwiftUI
import UsageCore

// Sections that appear only when turned on in Settings > Panel.

/// What a provider row shows when opened: token buckets, sessions, top model and its 30 days.
struct ProviderDetail: View {
    let total: Snapshot.ProviderTotal
    let last30: Snapshot.ProviderTotal?
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            line(L("Input"), Format.tokens(total.tokens.input),
                 L("Output"), Format.tokens(total.tokens.output))
            line(L("Cache read"), Format.tokens(total.tokens.cacheRead),
                 L("Cache write"), Format.tokens(total.tokens.cacheWrite))
            line(L("Sessions"), String(total.sessions),
                 L("Top model"), total.topModel ?? "—")
            if let last30 {
                line(L("30 days"), "~" + Format.money(last30.cost, in: currency),
                     L("Tokens"), Format.tokens(last30.tokens.total))
            }
        }
        .font(Theme.small)
        .padding(.leading, 15)
        .padding(.top, 2)
    }

    private func line(_ a: String, _ av: String, _ b: String, _ bv: String) -> some View {
        HStack(spacing: 0) {
            pair(a, av)
            pair(b, bv)
        }
    }

    private func pair(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: label).foregroundStyle(Theme.tertiary)
            Text(verbatim: value).foregroundStyle(Theme.secondary).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The period's most expensive project folders.
struct ProjectsTile: View {
    let projects: [Snapshot.ProjectTotal]
    var limit = 5
    var stretch = false
    @Environment(\.currency) private var currency

    var body: some View {
        Tile(icon: stretch ? "folder" : nil, title: L("Projects"), chip: stretch ? String(projects.count) : nil, stretch: stretch) {
            VStack(spacing: 7) {
                ForEach(projects.prefix(limit), id: \.name) { p in
                    HStack(spacing: 8) {
                        HStack(spacing: 2) {
                            ForEach(p.providers, id: \.self) { id in
                                Circle().fill(Theme.providerColor(id)).frame(width: 5, height: 5)
                            }
                        }
                        .frame(width: 18, alignment: .leading)
                        Text(verbatim: Theme.projectName(p.name)).font(Theme.row).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(verbatim: cost(p)).font(Theme.rowValue)
                        Text(verbatim: Format.tokens(p.tokens))
                            .font(Theme.rowValue).foregroundStyle(Theme.secondary)
                            .frame(width: 46, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func cost(_ p: Snapshot.ProjectTotal) -> String {
        if p.cost == 0 && p.unpricedTokens > 0 { return L("no price") }
        return "~" + Format.money(p.cost, in: currency) + (p.unpricedTokens > 0 ? "+" : "")
    }
}

/// How many log files each tool has on this Mac, and lines that could not be read.
struct CoverageLine: View {
    let coverage: Snapshot.Coverage

    var body: some View {
        let parts = Theme.providerIDs.compactMap { id -> String? in
            guard let n = coverage.files?[id], n > 0 else { return nil }
            let skipped = coverage.skipped?[id] ?? 0
            return "\(Theme.providerName(id)) \(n)" + (skipped > 0 ? " (−\(skipped))" : "")
        }
        if !parts.isEmpty {
            Label(L("Log files: \(parts.joined(separator: " · "))"), systemImage: "doc.text.magnifyingglass")
                .font(Theme.small)
                .foregroundStyle(Dot.sandInk2)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 4)
        }
    }
}

/// The panel's share picture: the cost in dots and each tool's share, on the sand.
struct ShareCard: View {
    let periodTitle: String
    let period: Snapshot.Period
    let currency: CurrencyDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: "Burnrate").font(Dot.title).foregroundStyle(Dot.sandInk)
                Spacer()
                Text(verbatim: periodTitle).font(Dot.label).foregroundStyle(Dot.sandInk2)
            }
            VStack(alignment: .leading, spacing: 12) {
                DotMatrixText(text: Format.money(period.cost, in: currency),
                              dot: DotFont.fit(Format.money(period.cost, in: currency), dot: 6, width: 256))
                Text(verbatim: L("\(Format.tokens(period.tokens.total)) tokens") + " · "
                    + Format.duration(period.activeS, hour: L("h"), minute: L("m")))
                    .font(Dot.small).foregroundStyle(Dot.ink2)
                VStack(spacing: 6) {
                    ForEach(period.byProvider, id: \.id) { p in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.providerColor(p.id)).frame(width: 6, height: 6)
                            Text(verbatim: Theme.providerName(p.id)).font(Dot.row)
                            Spacer()
                            Text(verbatim: "~" + Format.money(p.cost, in: currency)).font(Dot.rowValue)
                        }
                    }
                }
            }
            .padding(Dot.padding)
            .dotTile()
            Text(L("Estimated from list prices, not a bill.")).font(Dot.small).foregroundStyle(Dot.sandInk2)
        }
        .padding(18)
        .frame(width: 320)
        .background(SandBackground())
    }

    /// Renders the card at 2× and puts it on the pasteboard as PNG.
    @MainActor
    func copyToPasteboard() {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setData(png, forType: .png)
    }
}
