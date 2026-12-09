import SwiftUI

/// The five DotTiles footers. Each draws itself in when it appears (`DrawIn`), is decorative
/// (hidden from VoiceOver, the tile's text carries the value) and is drawn on a Canvas.

/// Ticks up to a mark: budget used, a limit window's fill. Past 1 the mark sits at the end in `over`.
struct TickSlider: View, @preconcurrency Animatable {
    let fraction: Double
    var ticks = 30
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let clamped = min(max(fraction, 0), 1) * progress
            let mark = Int((clamped * Double(ticks - 1)).rounded())
            let step = (size.width - 2) / CGFloat(ticks - 1)
            for i in 0..<ticks {
                let isMark = i == mark
                let h: CGFloat = isMark ? size.height : size.height * 0.57
                let rect = CGRect(x: CGFloat(i) * step, y: (size.height - h) / 2, width: 2, height: h)
                let color: Color = isMark && fraction > 1 ? Dot.over : Dot.ink
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color.opacity(isMark ? 1 : (i < mark ? 0.85 : 0.2))))
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// Bars joined edge to edge, the last one lit: daily spend.
struct StepBars: View, @preconcurrency Animatable {
    let values: [Double]
    var height: CGFloat = 26
    /// The bar drawn at full white; the last one when nil.
    var lit: Int?
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            guard !values.isEmpty else { return }
            let top = max(values.max() ?? 0, 0.0001)
            let w = size.width / CGFloat(values.count)
            for (i, v) in values.enumerated() {
                let h = max(size.height * CGFloat(v / top) * progress, v > 0 ? 3 : 1.5)
                let rect = CGRect(x: CGFloat(i) * w, y: size.height - h, width: w + 0.5, height: h)
                let on = i == (lit ?? values.count - 1)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(Dot.ink.opacity(on ? 1 : (v > 0 ? 0.62 : 0.18))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A grid of dots, one column per hour, lit from the bottom by `levels` (0…rows): activity today.
struct DotActivity: View, @preconcurrency Animatable {
    let levels: [Int]
    var rows = 3
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let cols = max(levels.count, 1)
            let d: CGFloat = 4
            let colStep = (size.width - d) / CGFloat(max(cols - 1, 1))
            let rowStep = (size.height - d) / CGFloat(max(rows - 1, 1))
            let lit = Int((Double(cols) * progress).rounded(.up))
            for c in 0..<cols {
                for r in 0..<rows {
                    let on = c < lit && levels[c] > r
                    let rect = CGRect(x: CGFloat(c) * colStep, y: size.height - d - CGFloat(r) * rowStep, width: d, height: d)
                    ctx.fill(Path(ellipseIn: rect), with: .color(Dot.ink.opacity(on ? 0.92 : 0.14)))
                }
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// Blocks as wide as their share: sessions, time per tool.
struct BlockStrip: View, @preconcurrency Animatable {
    let values: [Double]
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let total = values.reduce(0, +)
            guard total > 0 else {
                ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 3), with: .color(Dot.ink.opacity(0.14)))
                return
            }
            let gap: CGFloat = 3
            let usable = (size.width - gap * CGFloat(values.count - 1)) * progress
            var x: CGFloat = 0
            for (i, v) in values.enumerated() where v > 0 {
                let w = max(usable * CGFloat(v / total), 2)
                ctx.fill(Path(roundedRect: CGRect(x: x, y: 0, width: w, height: size.height), cornerRadius: 3),
                         with: .color(Dot.ink.opacity(i.isMultiple(of: 2) ? 0.9 : 0.5)))
                x += w + gap
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// Rising bars for the days of a period, the days gone lit: how far through the month.
struct RiseBars: View, @preconcurrency Animatable {
    let done: Int
    let total: Int
    var progress: Double = 1

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let n = max(total, 1)
            let gap: CGFloat = 2
            let w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
            for d in 1...n {
                let h = size.height * (0.1 + 0.9 * CGFloat(d) / CGFloat(n)) * progress
                let rect = CGRect(x: CGFloat(d - 1) * (w + gap), y: size.height - h, width: w, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(Dot.ink.opacity(d <= done ? 0.92 : 0.2)))
            }
        }
        .frame(height: 26)
        .accessibilityHidden(true)
    }
}

/// Draws a footer in when it first appears: hands it a progress that springs from 0 to 1.
struct DrawIn<Content: View>: View {
    @ViewBuilder let content: (Double) -> Content
    @State private var progress: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content(reduceMotion ? 1 : progress)
            .onAppear {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.86).delay(0.12)) { progress = 1 }
            }
    }
}
