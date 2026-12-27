import DotKit
import SwiftUI

/// The dark slab's colours.
enum Ink {
    static let text = Color(white: 0.97)
    static let second = Color(white: 0.64)
    static let engraved = Color(white: 0.54)
    static let unlit = Color(white: 0.155)
    static let sun = Color(red: 0.863, green: 0.702, blue: 0.392)
    static let moon = Color(red: 0.945, green: 0.898, blue: 0.690)
    static let rain = Color(red: 0.604, green: 0.659, blue: 0.961)
    static let mint = Color(red: 0.525, green: 0.808, blue: 0.671)
    static let rose = Color(red: 0.902, green: 0.608, blue: 0.659)
    static let cloud = Color(white: 0.62)
    static let cloudDark = Color(white: 0.42)
    static let live = Color(red: 0.49, green: 0.89, blue: 0.60)
}

extension SkyLayer {
    var color: Color {
        switch self {
        case .off: .clear
        case .glow: Ink.sun.opacity(0.32)
        case .star: Color(white: 0.72)
        case .moonDark: Ink.moon.opacity(0.14)
        case .moon: Ink.moon
        case .sun, .ray, .bolt: Ink.sun
        case .bird: Color(white: 0.5)
        case .rain: Ink.rain
        case .cloud: Ink.cloud
        case .cloudDark, .wind: Ink.cloudDark
        case .skyline: Color(white: 0.47)
        case .horizon: Color(white: 0.36)
        }
    }
}

enum Slab {
    static let width: CGFloat = 400
    static let padding: CGFloat = 16
    static let inset: CGFloat = 4
    static let pitch: CGFloat = 8
    static let dot: CGFloat = 6
    static let frame = 1.0 / 6
}

extension View {
    /// The raised slab: a soft top-lit gradient with a hairline edge.
    func slab(radius: CGFloat = 28) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(LinearGradient(colors: [Color(white: 0.185), Color(white: 0.125)], startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
        }
        .clipShape(shape)
        .environment(\.colorScheme, .dark)
    }

    /// Small capitals pressed into the slab.
    func engraved() -> some View {
        font(.system(size: 9.5, weight: .medium, design: .monospaced)).tracking(0.8).textCase(.uppercase).foregroundStyle(Ink.engraved)
            .shadow(color: .black.opacity(0.6), radius: 0, y: -0.5)
    }

    func readout() -> some View {
        font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Ink.second)
    }
}

/// A line cut into the slab.
struct Rule: View {
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(.black.opacity(0.5)).frame(height: 1)
            Rectangle().fill(.white.opacity(0.06)).frame(height: 1)
        }
        .accessibilityHidden(true)
    }
}

/// Text in the dot font with square pixels, each a little wider than its cell so strokes read bold.
struct PixelText: View {
    let text: String
    let pixel: CGFloat
    var color = Ink.text
    private static let bold: CGFloat = 1.5

    var body: some View {
        let glyphs = text.map(DotFont.glyph)
        let columns = glyphs.reduce(0) { $0 + $1[0].count } + max(glyphs.count - 1, 0)
        Canvas { context, _ in
            var path = Path()
            var left = 0
            for glyph in glyphs {
                for (y, row) in glyph.enumerated() {
                    for (x, bit) in row.enumerated() where bit == "1" {
                        path.addRect(CGRect(x: CGFloat(left + x) * pixel, y: CGFloat(y) * pixel, width: pixel * Self.bold, height: pixel))
                    }
                }
                left += glyph[0].count + 1
            }
            context.fill(path, with: .color(color))
        }
        .frame(width: (CGFloat(columns) + Self.bold - 1) * pixel, height: CGFloat(DotFont.rows) * pixel)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: text))
    }

    /// The largest pixel of `sizes` (largest first) at which `text` fits `width`.
    static func fit(_ text: String, sizes: [CGFloat], width: CGFloat) -> CGFloat {
        let columns = text.map { DotFont.glyph($0)[0].count + 1 }.reduce(0, +)
        return sizes.first { CGFloat(columns) * $0 <= width } ?? sizes.last ?? 2
    }
}

/// A `DotGlyph` at a size.
struct GlyphView: View {
    let glyph: DotGlyph
    var size: CGFloat = 21

    var body: some View {
        Canvas { context, canvas in
            let step = canvas.width / CGFloat(glyph.rows.count)
            for (y, row) in glyph.rows.enumerated() {
                for (x, letter) in row.enumerated() {
                    guard let ink = DotGlyph.inks[letter] else { continue }
                    let dot = CGRect(x: (CGFloat(x) + 0.1) * step, y: (CGFloat(y) + 0.1) * step, width: step * 0.8, height: step * 0.8)
                    context.fill(Path(dot), with: .color(ink.color))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A row of dots filled from the left, one run per colour, with an optional white dot at its tip.
struct DotBar: View {
    let runs: [(color: Color, dots: Int)]
    var count = LiteBoard.barDots
    var marksTip = false

    var body: some View {
        Canvas { context, _ in
            let colors = runs.flatMap { Array(repeating: $0.color, count: $0.dots) }
            for i in 0..<count {
                let isTip = marksTip && i == colors.count - 1
                let color = isTip ? Ink.text : i < colors.count ? colors[i] : Color(white: 0.21)
                context.fill(Path(CGRect(x: CGFloat(i) * Slab.pitch, y: 0, width: Slab.dot, height: Slab.dot)), with: .color(color))
            }
        }
        .frame(width: Self.width(count), height: Slab.dot)
        .accessibilityHidden(true)
    }

    static func width(_ count: Int) -> CGFloat { CGFloat(count) * Slab.pitch - (Slab.pitch - Slab.dot) }
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: localizationOverride ?? .module)
}

/// One language's strings in place of the system's; set only by the media renders.
nonisolated(unsafe) var localizationOverride: Bundle?
