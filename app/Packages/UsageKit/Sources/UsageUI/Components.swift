import SwiftUI
import UsageCore

extension EnvironmentValues {
    /// The currency the panel shows costs in.
    @Entry var currency: CurrencyDisplay = .usd
}

/// A glass tile with a label row (optional icon and chip) above its content: the panel's
/// sections and Settings' cards.
struct Tile<Content: View>: View {
    var icon: String?
    let title: String
    var chip: String?
    /// Grows to the height it is offered, so tiles side by side end level.
    var stretch = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 10, weight: .medium)).foregroundStyle(Dot.ink2).frame(width: 12)
                }
                Text(verbatim: title).font(Dot.label).foregroundStyle(Dot.ink2).lineLimit(1)
                Spacer(minLength: 4)
                if let chip { Chip(text: chip) }
            }
            content
        }
        .padding(.horizontal, Dot.padding)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, maxHeight: stretch ? .infinity : nil, alignment: .topLeading)
        .dotTile()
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
