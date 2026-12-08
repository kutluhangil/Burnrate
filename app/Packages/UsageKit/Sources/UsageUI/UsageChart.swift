import SwiftUI
import UsageCore

/// Stacked bars that rise out of the baseline one after another whenever the panel opens or the
/// period changes, and ease to new heights when the data refreshes.
struct UsageChart: View {
    let bars: [ChartBar]
    let period: String
    let shown: Bool
    @State private var grown = false
    @State private var hovered: Int?
    @Environment(\.currency) private var currency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 64
    private var monthly: Bool { bars.first?.id.count == 7 }

    var body: some View {
        Tile(icon: "chart.bar.fill", title: L("Spend"), chip: monthly ? L("Monthly") : L("Daily"), style: .ocean) {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in columns(in: geo.size) }
                    .frame(height: Self.height)
                axis
            }
        }
        .onChange(of: shown) { _, on in if on { grow() } }
        .onAppear { if shown { grow() } }
        .onChange(of: period) { _, _ in
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { grown = false }
            grow()
        }
    }

    private func columns(in size: CGSize) -> some View {
        let n = max(bars.count, 1)
        let spacing: CGFloat = n > 20 ? 2 : 4
        let width = max(1, (size.width - spacing * CGFloat(n - 1)) / CGFloat(n))
        let top = max(bars.map(\.cost).max() ?? 0, 0.000_1)
        return HStack(alignment: .bottom, spacing: spacing) {
            ForEach(Array(bars.enumerated()), id: \.element.id) { i, bar in
                Column(bar: bar, height: size.height * bar.cost / top, width: width)
                    .scaleEffect(x: 1, y: grown || reduceMotion ? 1 : 0.001, anchor: .bottom)
                    .opacity(hovered == nil || hovered == i ? 1 : 0.4)
                    .animation(reduceMotion ? nil : Theme.barSpring.delay(Double(i) * 0.03), value: grown)
                    .animation(.easeOut(duration: 0.15), value: hovered)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .bottomLeading)
        .overlay {
            // A line over the bar tops that draws itself after the bars have grown.
            Sparkline(values: bars.map(\.cost), color: Theme.aqua, drawn: grown, filled: false)
                .padding(.horizontal, width / 2)
                .opacity(hovered == nil ? 0.9 : 0.35)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let p): hovered = min(n - 1, max(0, Int(p.x / (width + spacing))))
            case .ended: hovered = nil
            }
        }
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

    private func grow() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(30))
            grown = true
        }
    }
}

/// One bar: provider segments stacked bottom-up in display order, rounded on top.
private struct Column: View {
    let bar: ChartBar
    let height: CGFloat
    let width: CGFloat

    var body: some View {
        let parts = Theme.providerIDs.compactMap { id in bar.costs[id].flatMap { $0 > 0 ? (id, $0) : nil } }
        Group {
            if parts.isEmpty || height < 1 {
                Capsule().fill(Theme.track).frame(width: width, height: 1.5)
            } else {
                VStack(spacing: 0) {
                    ForEach(parts.reversed(), id: \.0) { id, cost in
                        Rectangle().fill(Theme.providerColor(id)).frame(height: height * cost / bar.cost)
                    }
                }
                .frame(width: width)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: min(3, width / 2),
                                                  topTrailingRadius: min(3, width / 2), style: .continuous))
            }
        }
        .animation(.smooth(duration: 0.4), value: height)
    }
}
