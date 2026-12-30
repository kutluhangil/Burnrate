import DotKit
import SwiftUI

/// The dark slab's colours.
enum Ink {
    static let text = Color(white: 0.97)
    static let second = Color(white: 0.64)
    static let engraved = Color(white: 0.54)
    static let well = Color(white: 0.105)
    static let unlit = Color(white: 0.155)
    static let sun = Color(red: 0.863, green: 0.702, blue: 0.392)
    static let ember = Color(rgb: 0xE8915A)
    static let warn = Color(rgb: 0xE0705A)
    static let rain = Color(red: 0.604, green: 0.659, blue: 0.961)
    static let mint = Color(red: 0.525, green: 0.808, blue: 0.671)
    static let rose = Color(red: 0.902, green: 0.608, blue: 0.659)
    static let cloud = Color(white: 0.62)
    /// A cell of a meter that is not lit.
    static let off = Color(white: 0.21)
    static let live = Color(red: 0.49, green: 0.89, blue: 0.60)
}

/// The panel's picture tube: full colour, or one phosphor for everything.
public enum ScreenTint: String, CaseIterable, Sendable {
    case color, amber, green, ice

    var phosphor: Color? {
        switch self {
        case .color: nil
        case .amber: Color(rgb: 0xFFB648)
        case .green: Color(rgb: 0x6CF08B)
        case .ice: Color(rgb: 0xA9D8FF)
        }
    }

    var title: String {
        switch self {
        case .color: L("Colour")
        case .amber: L("Amber")
        case .green: L("Green")
        case .ice: L("Ice")
        }
    }
}

enum Slab {
    static let width: CGFloat = 400
    static let padding: CGFloat = 16
    static let inset: CGFloat = 4
    static let pitch: CGFloat = 8
    static let dot: CGFloat = 6
    static let gap: CGFloat = 8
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

    /// A surface sunk into the slab.
    func well(radius: CGFloat = 14) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(Ink.well)
            shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.6), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom))
        }
    }

    /// Small capitals pressed into the slab.
    func engraved() -> some View {
        font(.system(size: 9.5, weight: .medium, design: .monospaced)).tracking(0.8).textCase(.uppercase).foregroundStyle(Ink.engraved)
            .shadow(color: .black.opacity(0.6), radius: 0, y: -0.5)
    }

    /// Everything in the phosphor's one colour.
    @ViewBuilder func tinted(_ tint: ScreenTint) -> some View {
        if let phosphor = tint.phosphor { grayscale(1).colorMultiply(phosphor) } else { self }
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
        let size = Self.size(text, pixel: pixel)
        Canvas { context, _ in context.fill(Self.path(text, pixel: pixel), with: .color(color)) }
            .frame(width: size.width, height: size.height)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: text))
    }

    static func size(_ text: String, pixel: CGFloat) -> CGSize {
        CGSize(width: (CGFloat(max(columns(text) - 1, 0)) + bold - 1) * pixel, height: CGFloat(DotFont.rows) * pixel)
    }

    static func path(_ text: String, pixel: CGFloat) -> Path {
        var path = Path()
        var left = 0
        for glyph in text.map(DotFont.glyph) {
            for (y, row) in glyph.enumerated() {
                for (x, bit) in row.enumerated() where bit == "1" {
                    path.addRect(CGRect(x: CGFloat(left + x) * pixel, y: CGFloat(y) * pixel, width: pixel * bold, height: pixel))
                }
            }
            left += glyph[0].count + 1
        }
        return path
    }

    /// The largest pixel of `sizes` (largest first) at which `text` fits `width`.
    static func fit(_ text: String, sizes: [CGFloat], width: CGFloat) -> CGFloat {
        sizes.first { CGFloat(columns(text)) * $0 <= width } ?? sizes.last ?? 2
    }

    /// Every glyph with the gap after it.
    private static func columns(_ text: String) -> Int { text.reduce(0) { $0 + DotFont.glyph($1)[0].count + 1 } }
}

/// A row of dots filled from the left.
struct DotBar: View {
    let lit: Int
    let color: Color
    let count: Int
    var pitch: CGFloat = Slab.pitch
    var dot: CGFloat = Slab.dot

    var body: some View {
        Canvas { context, _ in
            for i in 0..<count {
                context.fill(Path(CGRect(x: CGFloat(i) * pitch, y: 0, width: dot, height: dot)),
                             with: .color(i < lit ? color : Ink.off))
            }
        }
        .frame(width: CGFloat(count) * pitch - (pitch - dot), height: dot)
        .accessibilityHidden(true)
    }
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: localizationOverride ?? .module)
}

/// The language the strings are in, whose capitals differ: i becomes İ in Turkish. Its own code is
/// one of the strings.
var stringsLocale: Locale { Locale(identifier: L("en")) }

/// One language's strings in place of the system's; set only by the media renders.
nonisolated(unsafe) var localizationOverride: Bundle?
