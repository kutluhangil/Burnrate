import SwiftUI

/// DotTiles design tokens (docs/PLAN-v0.6.0-quotadeck-dottiles.md §3): a sand panel with blurred
/// colour blooms, black glass tiles with white ink, and dot-matrix numerals.
enum Dot {
    /// Panel ground.
    static let sand = Color(hex: 0xEFE4D4)
    static let teal = Color(hex: 0x1E8A9C)
    static let pink = Color(hex: 0xE82494)
    static let lime = Color(hex: 0xC8C434)
    static let orange = Color(hex: 0xEE8440)

    /// Ink on the sand ground (header, section titles, footer). Both pass 4.5:1 on `sand`.
    static let sandInk = Color(hex: 0x1D1813)
    static let sandInk2 = Color(hex: 0x5A4D40)

    /// Tile glass: near black at 84 %, so the blooms behind it tint its edges.
    static let glass = Color(hex: 0x0A0A0C).opacity(0.84)
    static let ink = Color.white
    static let ink2 = Color.white.opacity(0.54)
    static let unit = Color.white.opacity(0.82)
    static let hairline = Color.white.opacity(0.13)
    /// Warm shadow under a tile, taken from the sand.
    static let shadow = Color(hex: 0x46230A).opacity(0.45)
    static let over = Color(hex: 0xFF5A6E)

    static let tileRadius: CGFloat = 18
    static let padding: CGFloat = 14
    static let gap: CGFloat = 10

    static let label = Font.system(size: 12, weight: .regular)
    static let small = Font.system(size: 11, weight: .regular).monospacedDigit()
    static let row = Font.system(size: 12.5, weight: .regular)
    static let rowValue = Font.system(size: 12.5, weight: .regular).monospacedDigit()
    static let title = Font.system(size: 15, weight: .regular)
}

/// The sand ground with four blurred blooms (teal, pink, yellow-green, orange) down its height.
/// Opaque: nothing of the desktop shows through.
struct SandBackground: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = max(geo.size.height, 1)
            let d = w * 0.76
            ZStack(alignment: .topLeading) {
                Dot.sand
                bloom(Dot.teal.opacity(0.66), d, x: -0.24 * w, y: -0.06 * d)
                bloom(Dot.pink.opacity(0.5), d * 0.92, x: w - d * 0.6, y: 0.26 * h)
                bloom(Dot.lime.opacity(0.62), d, x: -0.2 * w, y: 0.54 * h)
                bloom(Dot.orange.opacity(0.6), d, x: w - d * 0.66, y: 0.8 * h)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    private func bloom(_ color: Color, _ size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        // A soft radial falloff rather than a blur filter: same look, drawn once, and it renders in snapshots.
        Circle()
            .fill(RadialGradient(colors: [color, color.opacity(0.5), color.opacity(0)], center: .center,
                                 startRadius: 0, endRadius: size * 0.65))
            .frame(width: size * 1.3, height: size * 1.3)
            .offset(x: x - size * 0.15, y: y - size * 0.15)
    }
}

extension View {
    /// A DotTiles tile: black glass, a hairline inner edge, a warm shadow, and a slight lift on hover.
    func dotTile(radius: CGFloat = Dot.tileRadius) -> some View {
        modifier(DotTileStyle(radius: radius))
    }

    /// The panel ground: sand and blooms, clipped to the panel's corners, always in dark ink mode for tiles.
    func sandPanel(cornerRadius: CGFloat = Theme.panelRadius) -> some View {
        background(SandBackground())
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5))
    }
}

private struct DotTileStyle: ViewModifier {
    let radius: CGFloat
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let lifted = hover && !reduceMotion
        content
            .foregroundStyle(Dot.ink)
            .background(Dot.glass, in: shape)
            .overlay(shape.strokeBorder(Dot.hairline, lineWidth: 0.5))
            .shadow(color: Dot.shadow, radius: lifted ? 16 : 13, y: lifted ? 14 : 11)
            .offset(y: lifted ? -1 : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: lifted)
            .onHover { hover = $0 }
            .environment(\.colorScheme, .dark)
    }
}

/// A tile's label row: an optional provider dot, the label, and an optional trailing note.
struct DotLabel: View {
    let text: String
    var dot: Color?
    var trailing: String?

    var body: some View {
        HStack(spacing: 6) {
            if let dot { Circle().fill(dot).frame(width: 6, height: 6) }
            Text(verbatim: text).lineLimit(1)
            Spacer(minLength: 4)
            if let trailing { Text(verbatim: trailing).lineLimit(1) }
        }
        .font(Dot.label)
        .foregroundStyle(Dot.ink2)
    }
}

/// A small pill on the sand: measured, derived, stale, idle.
struct DotBadge: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 10))
            .foregroundStyle(Dot.unit)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Dot.glass, in: .capsule)
            .fixedSize()
    }
}

/// A segmented control on the sand: a pale track, the chosen option on black glass.
struct SandPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let on = selection == option.value
                Button {
                    withAnimation(.spring(duration: 0.3)) { selection = option.value }
                } label: {
                    Text(verbatim: option.label)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .foregroundStyle(on ? Dot.ink : Dot.sandInk)
                        .background {
                            if on { Capsule().fill(Dot.glass).matchedGeometryEffect(id: "sel", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.45)))
    }
}
