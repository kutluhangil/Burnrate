import SwiftUI

/// A 7-row dot font: digits are 5 columns wide, punctuation narrower. Characters it does not have
/// draw as a blank space.
enum DotFont {
    static let rows = 7

    static let glyphs: [Character: [String]] = [
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        "$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
        "€": ["00111", "01000", "11110", "01000", "11110", "01000", "00111"],
        "£": ["00110", "01001", "01000", "11100", "01000", "01000", "11111"],
        "₺": ["01000", "01010", "01100", "11000", "01001", "01001", "00110"],
        "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
        "-": ["000", "000", "000", "111", "000", "000", "000"],
        "—": ["000", "000", "000", "111", "000", "000", "000"],
        "~": ["00000", "00000", "01000", "10101", "00010", "00000", "00000"],
        ".": ["0", "0", "0", "0", "0", "0", "1"],
        ",": ["00", "00", "00", "00", "00", "01", "10"],
        ":": ["0", "0", "1", "0", "0", "1", "0"],
        "°": ["010", "101", "010", "000", "000", "000", "000"],
        "h": ["10000", "10000", "10110", "11001", "10001", "10001", "10001"],
        "m": ["00000", "00000", "11010", "10101", "10101", "10101", "10101"],
        "s": ["00000", "00000", "01111", "10000", "01110", "00001", "11110"],
        "d": ["00001", "00001", "01101", "10011", "10001", "10011", "01101"],
        "k": ["10000", "10000", "10010", "10100", "11000", "10100", "10010"],
        "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
        "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
        " ": ["00", "00", "00", "00", "00", "00", "00"],
    ]

    static func glyph(_ c: Character) -> [String] { glyphs[c] ?? glyphs[" "]! }

    /// Gap between dots, and between glyphs, for a dot size.
    static func dotGap(_ dot: CGFloat) -> CGFloat { max(1, (dot * 0.35).rounded()) }
    static func glyphGap(_ dot: CGFloat) -> CGFloat { (dot * 1.2).rounded() }

    /// The largest dot size, at most `dot`, at which `text` fits `width`.
    static func fit(_ text: String, dot: CGFloat, width: CGFloat?) -> CGFloat {
        guard let width else { return dot }
        var d = dot
        while d > 2, size(of: text, dot: d).width > width { d -= 0.5 }
        return d
    }

    static func size(of text: String, dot: CGFloat) -> CGSize {
        let gap = dotGap(dot)
        let widths = text.map { CGFloat(glyph($0)[0].count) }
        let columns = widths.reduce(0, +)
        let inner = widths.reduce(0) { $0 + max($1 - 1, 0) }
        let width = columns * dot + inner * gap + CGFloat(max(widths.count - 1, 0)) * glyphGap(dot)
        return CGSize(width: max(width, 0), height: CGFloat(rows) * dot + CGFloat(rows - 1) * gap)
    }
}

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
