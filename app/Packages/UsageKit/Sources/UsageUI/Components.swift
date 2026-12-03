import SwiftUI
import UsageCore

extension EnvironmentValues {
    /// The currency the panel shows costs in.
    @Entry var currency: CurrencyDisplay = .usd
}

/// Rounded card with an icon, a title and an optional chip, as in Pulse.
struct Tile<Content: View>: View {
    let icon: String
    let title: String
    var chip: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 12)
                Text(verbatim: title).font(Theme.title).foregroundStyle(Theme.secondary).lineLimit(1)
                Spacer(minLength: 4)
                if let chip { Chip(text: chip) }
            }
            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tileBackground()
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

    /// Fades and slides a section in, `index` steps after the panel opens.
    func reveal(_ index: Int, shown: Bool) -> some View {
        modifier(Reveal(index: index, shown: shown))
    }
}

private struct Reveal: ViewModifier {
    let index: Int
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : -8)
            .animation(Theme.openSpring.delay(0.035 * Double(index)), value: shown)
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
