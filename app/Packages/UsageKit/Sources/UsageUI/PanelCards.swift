import SwiftUI
import UsageCore

// The glow-widgets cards at the top of the panel: the sunset total and the two stat cards.

// MARK: Summary

/// The period's total on a sunset card. With a budget, a sun climbs an arc as the money is spent.
struct Summary: View {
    let period: Snapshot.Period
    let budget: Double
    let scanning: Bool
    let progress: Double
    @State private var shownCost = 0.0
    @State private var spent = 0.0
    @Environment(\.currency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                CountingText(value: shownCost) { [currency] in "~" + Format.money($0, in: currency) }
                    .font(Theme.bigNumber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .shadow(color: Theme.neonPink.opacity(0.45), radius: 10)
                Spacer()
                Chip(text: L("API equivalent"))
                    .help(L("Estimated from list prices, not a bill."))
            }
            if budget > 0 {
                BudgetArc(progress: spent, over: period.cost >= budget)
                    .frame(height: 34)
                HStack {
                    Text(L("\(percent)% of budget"))
                        .foregroundStyle(period.cost >= budget ? Theme.over : Theme.pastelYellow)
                    Spacer()
                    Text(L("Limit \(Format.money(budget, in: currency))")).foregroundStyle(Theme.secondary)
                }
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .textCase(.uppercase)
            }
            if let forecast = period.forecast {
                // Month only: where the month ends if it keeps this pace.
                Text(L("At this pace ≈ \(Format.money(forecast, in: currency)) by month end"))
                    .font(Theme.small.monospacedDigit())
                    .foregroundStyle(budget > 0 && forecast > budget ? Theme.over : Theme.secondary)
                    .help(L("This month's cost so far, carried to the month's end at the same daily pace."))
            }
            if scanning {
                Text(L("Scanning \(Int(progress * 100))%")).font(Theme.small).foregroundStyle(Theme.live)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(.sunset, breathes: true)
        .onAppear { animate(duration: 0.9) }
        .onChange(of: period.cost) { _, _ in animate(duration: 0.5) }
        .onChange(of: budget) { _, _ in animate(duration: 0.5) }
    }

    private var percent: Int { Int((period.cost / budget * 100).rounded()) }

    private func animate(duration: Double) {
        withAnimation(.easeOut(duration: duration)) { shownCost = period.cost }
        let target = budget > 0 ? min(period.cost / budget, 1) : 0
        withAnimation(.spring(response: 1.2, dampingFraction: 0.9).delay(0.2)) { spent = target }
    }
}

/// glow-widgets' golden-hour arc: a faint track, the spent part lit from yellow to pink, a white
/// sun at the tip and a soft glow around it that breathes.
struct BudgetArc: View, @preconcurrency Animatable {
    var progress: Double
    let over: Bool
    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let curve = Curve(size: geo.size)
            let sun = curve.point(progress)
            ZStack {
                RadialGradient(colors: [Theme.pastelYellow.opacity(0.55), Theme.sunset.opacity(0.18), .clear],
                               center: .center, startRadius: 0, endRadius: 46)
                    .frame(width: 92, height: 92)
                    .position(sun)
                    .opacity(bright ? 1 : 0.7)
                curve.path(to: 1).stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                curve.path(to: progress)
                    .stroke(LinearGradient(colors: over ? [Theme.over, Theme.over] : [Theme.pastelYellow, Theme.sunset, Theme.neonPink],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .shadow(color: (over ? Theme.over : Theme.sunset).opacity(0.6), radius: 6)
                Circle().fill(.white).frame(width: 11, height: 11)
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    .position(sun)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) { bright = true }
        }
        .accessibilityHidden(true)
    }

    /// A shallow quadratic arc across the card.
    struct Curve {
        let p0: CGPoint
        let p1: CGPoint
        let p2: CGPoint

        init(size: CGSize) {
            p0 = CGPoint(x: 6, y: size.height - 4)
            p1 = CGPoint(x: size.width / 2, y: -size.height * 0.55)
            p2 = CGPoint(x: size.width - 6, y: size.height - 2)
        }

        func point(_ t: Double) -> CGPoint {
            let a = lerp(p0, p1, t)
            return lerp(a, lerp(p1, p2, t), t)
        }

        /// The arc from its start to parameter t (de Casteljau split, so the sun sits on its tip).
        func path(to t: Double) -> Path {
            Path { path in
                path.move(to: p0)
                path.addQuadCurve(to: point(t), control: lerp(p0, p1, t))
            }
        }

        private func lerp(_ a: CGPoint, _ b: CGPoint, _ t: Double) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }
}

// MARK: Stat cards

/// Tokens on a mint card, with the last days drawn as a line that draws itself.
struct TokensCard: View {
    let total: Int64
    let series: [Double]
    let shown: Bool
    @State private var counted = 0.0

    var body: some View {
        StatCard(style: .mint, icon: "circle.hexagongrid.fill", label: L("Tokens")) {
            CountingText(value: counted) { Format.tokens(Int64($0)) }
        } footer: {
            Sparkline(values: series, color: CardStyle.mint.glow, drawn: shown).frame(height: 22)
        }
        .onAppear { count() }
        .onChange(of: total) { _, _ in count() }
    }

    private func count() {
        withAnimation(.easeOut(duration: 1.1)) { counted = Double(total) }
    }
}

/// Active time and sessions on a coral card, with each tool's share of the time as a lit bar.
struct ActiveCard: View {
    let period: Snapshot.Period
    @State private var filled = false

    var body: some View {
        StatCard(style: .coral, icon: "clock.fill", label: L("\(period.sessions) sessions")) {
            Text(verbatim: Format.duration(period.activeS, hour: L("h"), minute: L("m")))
        } footer: {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(period.byProvider, id: \.id) { p in
                        Capsule()
                            .fill(Theme.providerColor(p.id))
                            .frame(width: max(3, (geo.size.width - 2 * CGFloat(period.byProvider.count - 1))
                                       * share(p) * (filled ? 1 : 0)))
                            .shadow(color: Theme.providerColor(p.id).opacity(0.6), radius: 3)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 5)
            .padding(.top, 9)
            .padding(.bottom, 8)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { filled = true }
        }
    }

    private func share(_ p: Snapshot.ProviderTotal) -> CGFloat {
        let total = period.byProvider.reduce(Int64(0)) { $0 + $1.activeS }
        return total > 0 ? CGFloat(p.activeS) / CGFloat(total) : 0
    }
}

/// Small card: icon and label on top, a big value, and something drawn underneath.
private struct StatCard<Value: View, Footer: View>: View {
    let style: CardStyle
    let icon: String
    let label: String
    @ViewBuilder var value: Value
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(verbatim: label)
                    .font(.system(size: 9.5, weight: .bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundStyle(style.glow)
            }
            value
                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            footer
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glowCard(style)
    }
}

/// A smooth line over a soft fill that draws itself from left to right.
struct Sparkline: View {
    let values: [Double]
    let color: Color
    let drawn: Bool
    var filled = true
    @State private var trim = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let points = Self.points(values, in: geo.size)
            ZStack {
                Self.smooth(points, closingTo: geo.size.height)
                    .fill(LinearGradient(colors: [color.opacity(0.32), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .opacity(filled ? trim : 0)
                Self.smooth(points)
                    .trim(from: 0, to: trim)
                    .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .shadow(color: color.opacity(0.7), radius: 4)
            }
        }
        .onAppear { if drawn { draw() } }
        .onChange(of: drawn) { _, on in if on { draw() } else { trim = 0 } }
        .accessibilityHidden(true)
    }

    private func draw() {
        if reduceMotion { trim = 1 } else {
            withAnimation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 1.6).delay(0.3)) { trim = 1 }
        }
    }

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [CGPoint(x: 0, y: size.height), CGPoint(x: size.width, y: size.height)] }
        let top = max(values.max() ?? 0, 0.000_1)
        return values.enumerated().map { i, v in
            CGPoint(x: size.width * CGFloat(i) / CGFloat(values.count - 1),
                    y: size.height - 2 - (size.height - 4) * CGFloat(v / top))
        }
    }

    /// Catmull-Rom style curve through the points; closed down to `floor` when given.
    static func smooth(_ points: [CGPoint], closingTo floor: CGFloat? = nil) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for i in 1..<points.count {
                let p0 = points[max(i - 2, 0)], p1 = points[i - 1], p2 = points[i], p3 = points[min(i + 1, points.count - 1)]
                // Control points stay between the two ends' heights, so the curve never overshoots.
                let low = min(p1.y, p2.y), high = max(p1.y, p2.y)
                path.addCurve(to: p2,
                              control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: min(max(p1.y + (p2.y - p0.y) / 6, low), high)),
                              control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: min(max(p2.y - (p3.y - p1.y) / 6, low), high)))
            }
            if let floor, let last = points.last {
                path.addLine(to: CGPoint(x: last.x, y: floor))
                path.addLine(to: CGPoint(x: first.x, y: floor))
                path.closeSubpath()
            }
        }
    }
}
