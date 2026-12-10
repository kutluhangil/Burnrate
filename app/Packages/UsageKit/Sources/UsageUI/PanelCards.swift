import SwiftUI
import UsageCore

// The tiles at the top of the panel: the period's cost, then tokens and active time side by side.

// MARK: Summary

/// The period's cost in large dots. With a budget, a tick slider shows how much of it is spent.
struct Summary: View {
    let period: Snapshot.Period
    let budget: Double
    let scanning: Bool
    let progress: Double
    /// Grows to the height it is offered, so it ends level with a tile beside it.
    var stretch = false
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DotLabel(text: L("Cost · all tools"), trailing: L("API equivalent"))
                .help(L("Estimated from list prices, not a bill."))
            DotNumber(value: period.cost, format: { [currency] in Format.money($0, in: currency) }, dot: 6,
                      maxWidth: Theme.panelWidth - 2 * (Theme.padding + Dot.padding))
            if budget > 0 {
                VStack(alignment: .leading, spacing: 7) {
                    DrawIn { TickSlider(fraction: period.cost / budget, progress: $0) }
                    HStack {
                        Text(L("\(percent)% of budget")).foregroundStyle(period.cost >= budget ? Theme.over : Dot.ink2)
                        Spacer()
                        Text(L("Limit \(Format.money(budget, in: currency))"))
                    }
                }
            }
            if let forecast = period.forecast {
                // Month only: where the month ends if it keeps this pace.
                Text(L("At this pace ≈ \(Format.money(forecast, in: currency)) by month end"))
                    .foregroundStyle(budget > 0 && forecast > budget ? Theme.over : Dot.ink2)
                    .help(L("This month's cost so far, carried to the month's end at the same daily pace."))
            }
            if scanning {
                Text(L("Scanning \(Int(progress * 100))%")).foregroundStyle(Theme.live)
            }
        }
        .font(Dot.small)
        .foregroundStyle(Dot.ink2)
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, maxHeight: stretch ? .infinity : nil, alignment: .topLeading)
        .dotTile()
    }

    private var percent: Int { Int((period.cost / budget * 100).rounded()) }
}

// MARK: Stat tiles

/// Tokens in dots, with the period's days (or months) as columns of lit dots.
struct TokensCard: View {
    let total: Int64
    let series: [Double]

    var body: some View {
        StatTile(label: L("Tokens")) {
            DotNumber(value: Double(total), format: { Format.tokens(Int64($0)) }, dot: 3, maxWidth: 120)
        } footer: {
            DrawIn { DotActivity(levels: Self.levels(series), progress: $0) }
        }
    }

    /// Each value as 0…3 lit dots, relative to the largest; any use lights at least one.
    static func levels(_ values: [Double]) -> [Int] {
        let top = values.max() ?? 0
        guard top > 0 else { return values.map { _ in 0 } }
        return values.map { $0 > 0 ? max(1, Int((3 * $0 / top).rounded(.up))) : 0 }
    }
}

/// Active time as h:mm in dots, with each tool's share of it as a strip of blocks.
struct ActiveCard: View {
    let period: Snapshot.Period

    var body: some View {
        StatTile(label: L("Active time")) {
            DotMatrixText(text: Self.clock(period.activeS), dot: 3)
                .accessibilityLabel(Text(verbatim: Format.duration(period.activeS, hour: L("h"), minute: L("m"))))
        } footer: {
            DrawIn { BlockStrip(values: period.byProvider.map { Double($0.activeS) }, progress: $0) }
        }
    }

    /// "3:07": hours and minutes, which the dot font can draw in any language.
    static func clock(_ seconds: Int64) -> String {
        String(format: "%lld:%02lld", seconds / 3600, (seconds % 3600) / 60)
    }
}

/// A half-width tile: a label, a value in dots, and a footer drawing.
private struct StatTile<Value: View, Footer: View>: View {
    let label: String
    var trailing: String?
    @ViewBuilder var value: Value
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DotLabel(text: label, trailing: trailing)
            value.frame(height: 27, alignment: .leading).padding(.top, 10).padding(.bottom, 11)
            footer.frame(height: 18, alignment: .bottom)
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
    }
}
