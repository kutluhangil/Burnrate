import SwiftUI
import UsageCore

extension EnvironmentValues {
    /// The currency the panel shows costs in.
    @Entry var currency: CurrencyDisplay = .usd
}

/// Rounded card with an icon, a title and an optional chip. With a style it is a glowing panel
/// card; without one (Settings) it keeps the quiet tinted tile.
struct Tile<Content: View>: View {
    let icon: String
    let title: String
    var chip: String?
    var style: CardStyle?
    @ViewBuilder var content: Content

    var body: some View {
        let card = VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(style?.glow ?? Theme.accent)
                    .frame(width: 12)
                Text(verbatim: title).font(Theme.title).foregroundStyle(Theme.secondary).lineLimit(1)
                Spacer(minLength: 4)
                if let chip { Chip(text: chip) }
            }
            content
        }
        .padding(style == nil ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        if let style { card.glowCard(style) } else { card.tileBackground() }
    }
}

struct Chip: View {
    let text: String
    var color: Color?

    var body: some View {
        Text(verbatim: text)
            .font(Theme.chip)
            .foregroundStyle(color ?? Theme.ink.opacity(0.85))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background((color ?? .white).opacity(color == nil ? 0.10 : 0.16), in: .rect(cornerRadius: 5))
    }
}

extension View {
    func tileBackground() -> some View {
        background(Theme.tileFill, in: .rect(cornerRadius: Theme.tileRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .strokeBorder(Theme.tileStroke, lineWidth: 0.5))
    }

    /// glow-widgets' card surface: own gradient, pointer tilt and sheen, optional breathing light.
    func glowCard(_ style: CardStyle, breathes: Bool = false) -> some View {
        modifier(GlowCard(style: style, breathes: breathes))
    }

    /// Brings a section in out of a blur, `index` steps after the panel opens.
    func reveal(_ index: Int, shown: Bool) -> some View {
        modifier(Reveal(index: index, shown: shown))
    }
}

private struct Reveal: ViewModifier {
    let index: Int
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = shown || reduceMotion
        content
            .opacity(shown ? 1 : 0)
            .blur(radius: still ? 0 : 8)
            .scaleEffect(still ? 1 : 0.94)
            .offset(y: still ? 0 : 10)
            .animation(.spring(response: 0.7, dampingFraction: 0.86).delay(0.07 * Double(index)), value: shown)
    }
}

struct GlowCard: ViewModifier {
    let style: CardStyle
    let breathes: Bool
    /// Pointer position inside the card, 0…1 on each axis; nil when the pointer is outside.
    @State private var pointer: UnitPoint?
    @State private var size = CGSize(width: 1, height: 1)
    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous) }
    private var tracking: Bool { pointer != nil && !reduceMotion }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    style.fill
                    RadialGradient(colors: [style.glow.opacity(0.22), .clear], center: UnitPoint(x: 0.2, y: 0),
                                   startRadius: 0, endRadius: 160)
                        .opacity(breathes ? (bright ? 1 : 0.4) : 0)
                }
            }
            .overlay {
                RadialGradient(colors: [.white.opacity(0.14), .clear], center: pointer ?? .top,
                               startRadius: 0, endRadius: 170)
                    .opacity(tracking ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0.14), location: 0),
                                                              .init(color: .white.opacity(0.05), location: 0.25)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.5), radius: 14, y: 9)
            .rotation3DEffect(.degrees(tracking ? (0.5 - (pointer?.y ?? 0.5)) * 6 : 0), axis: (1, 0, 0), perspective: 0.5)
            .rotation3DEffect(.degrees(tracking ? ((pointer?.x ?? 0.5) - 0.5) * 6 : 0), axis: (0, 1, 0), perspective: 0.5)
            .scaleEffect(tracking ? 1.012 : 1)
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: pointer)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let p):
                    pointer = UnitPoint(x: p.x / max(size.width, 1), y: p.y / max(size.height, 1))
                case .ended: pointer = nil
                }
            }
            .onAppear {
                guard breathes, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) { bright = true }
            }
    }
}

/// Text whose number counts to its new value instead of jumping.
struct CountingText: View, @preconcurrency Animatable {
    var value: Double
    let format: (Double) -> String

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(verbatim: format(value))
    }
}
