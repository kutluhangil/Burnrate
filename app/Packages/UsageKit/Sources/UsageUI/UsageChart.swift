import SwiftUI
import UsageCore

/// Spend per day (or month) as step bars, the latest lit. Hovering lights a bar and names its day
/// and cost under the chart.
struct UsageChart: View {
    let bars: [ChartBar]
    let period: String
    @State private var hovered: Int?
    @Environment(\.currency) private var currency

    private var monthly: Bool { bars.first?.id.count == 7 }

    var body: some View {
        Tile(title: L("Spend"), chip: monthly ? L("Monthly") : L("Daily")) {
            VStack(alignment: .leading, spacing: 6) {
                DrawIn { StepBars(values: bars.map(\.cost), height: 44, lit: hovered, progress: $0) }
                    .id(period)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let p): hovered = index(at: p.x)
                        case .ended: hovered = nil
                        }
                    }
                axis
            }
        }
    }

    private func index(at x: CGFloat) -> Int? {
        guard !bars.isEmpty else { return nil }
        let width = Theme.panelWidth - 2 * (Theme.padding + Dot.padding)
        return min(bars.count - 1, max(0, Int(x / (width / CGFloat(bars.count)))))
    }

    private var axis: some View {
        HStack {
            if let i = hovered, bars.indices.contains(i) {
                let bar = bars[i]
                Text(bar.date, format: monthly ? .dateTime.month(.wide).year()
                                               : .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                Spacer()
                Text(verbatim: "~" + Format.money(bar.cost, in: currency) + " · " + Format.tokens(bar.tokenTotal))
            } else if let first = bars.first, let last = bars.last {
                Text(first.date, format: axisFormat)
                Spacer()
                Text(last.date, format: axisFormat)
            }
        }
        .font(Theme.small)
        .foregroundStyle(Theme.tertiary)
    }

    private var axisFormat: Date.FormatStyle {
        monthly ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.day().month(.abbreviated)
    }
}
