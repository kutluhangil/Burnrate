import DotKit
import SwiftUI

/// Text drawn in the dot font. Unlit dots stay faintly visible, as on a real matrix display.
struct DotMatrixText: View {
    let text: String
    var dot: CGFloat = 5
    var color: Color = Dot.ink
    var unlit: Double = 0.09

    var body: some View {
        let size = DotFont.size(of: text, dot: dot)
        Canvas { ctx, _ in
            let gap = DotFont.dotGap(dot)
            var x: CGFloat = 0
            for ch in text {
                let rows = DotFont.glyph(ch)
                for (r, row) in rows.enumerated() {
                    for (c, bit) in row.enumerated() {
                        let rect = CGRect(x: x + CGFloat(c) * (dot + gap), y: CGFloat(r) * (dot + gap), width: dot, height: dot)
                        ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(bit == "1" ? 0.94 : unlit)))
                    }
                }
                let cols = CGFloat(rows[0].count)
                x += cols * dot + max(cols - 1, 0) * gap + DotFont.glyphGap(dot)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: text))
    }
}

/// A number in the dot font that counts up from zero when it appears and from its old value when
/// it changes. Static under Reduce Motion.
struct DotNumber: View {
    let value: Double
    let format: (Double) -> String
    var dot: CGFloat = 5
    var color: Color = Dot.ink
    /// Shrinks the dots so the final text fits this width.
    var maxWidth: CGFloat?
    /// A reading that changes every second or two: counts up once, then jumps to new values.
    var live = false

    @State private var shown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = DotFont.fit(format(value), dot: dot, width: maxWidth)
        CountingDots(value: reduceMotion ? value : shown, format: format, dot: size, color: color)
            .onAppear { withAnimation(.easeOut(duration: 1.1)) { shown = value } }
            .onChange(of: value) { _, new in
                if live { shown = new } else { withAnimation(.easeOut(duration: 0.6)) { shown = new } }
            }
    }
}

private struct CountingDots: View, @preconcurrency Animatable {
    var value: Double
    let format: (Double) -> String
    let dot: CGFloat
    let color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        DotMatrixText(text: format(value), dot: dot, color: color)
    }
}
