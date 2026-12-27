import SwiftUI
import UsageCore

/// What each tool used in the period.
struct ToolsTile: View {
    let board: LiteBoard
    let currency: CurrencyDisplay
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(board.tools, id: \.id) { tool in
                let character = ToolCharacter.of(tool.id)
                HStack(spacing: 8) {
                    PixelArtView(art: character.working(1), inks: character.inks, pixel: 1.6)
                    Text(LiteTools.shortName(tool.id)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: "\(Format.tokens(tool.tokens.total, locale: locale)), \(Format.duration(tool.activeS, hour: L("h"), minute: L("m")))")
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
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .well()
    }

    private func cost(_ tool: Snapshot.ProviderTotal) -> String {
        if tool.cost == 0 && tool.unpricedTokens > 0 { return "–" }
        return Format.money(tool.cost, in: currency, locale: locale) + (tool.unpricedTokens > 0 ? "+" : "")
    }
}
