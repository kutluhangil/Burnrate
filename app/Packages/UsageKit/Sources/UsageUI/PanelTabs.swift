import SwiftUI
import UsageCore

/// The panel's pages: Overview, then one per tool with limits worth a page of their own.
enum PanelPage {
    static let overview = "overview"
    static let providers = ["claude", "codex", "antigravity"]
    static let all = [overview] + providers

    /// The page the panel opens on: the tool that is working now when following is on, else Overview.
    static func initial(working: String?, follow: Bool) -> String {
        guard follow, let working, providers.contains(working) else { return overview }
        return working
    }
}

/// Tabs under the header, the inverse of the period picker: a black glass track with the chosen
/// page on sand. Each tab is a mark, like an icon in the Dock: it grows under the pointer and its
/// name floats above it. A tool's tab carries a hairline of the limit it has left and glows while
/// the tool works.
struct PanelTabs: View {
    @Binding var selection: String
    /// Fraction left of each tool's tightest reading.
    let left: [String: Double]
    let working: Set<String>
    @Namespace private var ns
    @State private var hover: String?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PanelPage.all, id: \.self) { page in
                let on = selection == page
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { selection = page }
                } label: {
                    label(page, on: on)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if on { Capsule().fill(Dot.sand).matchedGeometryEffect(id: "tab", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(DockPress())
                .onHover { inside in
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        if inside { hover = page } else if hover == page { hover = nil }
                    }
                }
                .overlay(alignment: .top) {
                    if hover == page {
                        TabTip(title: name(page), detail: detail(page))
                            .fixedSize()
                            .offset(y: -34)
                            .transition(.opacity.combined(with: .offset(y: 4)))
                            .allowsHitTesting(false)
                    }
                }
                .zIndex(hover == page ? 1 : 0)
                .accessibilityLabel(name(page))
                .accessibilityValue(detail(page) ?? "")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Dot.glass, in: .capsule)
        .overlay(Capsule().strokeBorder(Dot.hairline, lineWidth: 0.5))
        .shadow(color: Dot.shadow.opacity(0.6), radius: 8, y: 6)
    }

    private func name(_ page: String) -> String {
        page == PanelPage.overview ? L("Overview") : Theme.providerName(page)
    }

    private func label(_ page: String, on: Bool) -> some View {
        let overview = page == PanelPage.overview
        let lifted = hover == page
        return VStack(spacing: 4) {
            Group {
                if overview {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(on ? Dot.sandInk : Dot.ink)
                        .frame(width: 18, height: 18)
                } else {
                    ProviderLogo(provider: page, size: 18)
                        .modifier(WorkGlow(color: Theme.providerColor(page), on: working.contains(page)))
                }
            }
            .scaleEffect(lifted ? 1.18 : 1)
            .offset(y: lifted ? -1.5 : 0)
            LeftLine(fraction: overview ? nil : left[page], color: overview ? Dot.ink : Theme.providerColor(page),
                     track: on ? Dot.sandInk : Dot.ink)
        }
    }

    /// "31% left of the tightest limit", for the tip and VoiceOver.
    private func detail(_ page: String) -> String? {
        guard page != PanelPage.overview else { return L("Every tool, this Mac and Docker") }
        guard let f = left[page] else { return working.contains(page) ? L("Working") : nil }
        return L("\(String(Int((f * 100).rounded())))% left of the tightest limit")
    }
}

/// A Dock press: the tab dips a little while held.
private struct DockPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The name that floats above a tab under the pointer.
private struct TabTip: View {
    let title: String
    let detail: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: title).font(.system(size: 11, weight: .semibold))
            if let detail { Text(verbatim: detail).font(.system(size: 10.5)).foregroundStyle(Dot.ink2) }
        }
        .foregroundStyle(Dot.ink)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color(hex: 0x0A0A0C).opacity(0.94), in: .capsule)
        .overlay(Capsule().strokeBorder(Dot.hairline, lineWidth: 0.5))
        .shadow(color: Dot.shadow.opacity(0.5), radius: 6, y: 4)
    }
}

/// A soft glow that breathes behind a tool's mark while it works.
private struct WorkGlow: ViewModifier {
    let color: Color
    let on: Bool
    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .shadow(color: on ? color.opacity(bright ? 0.95 : 0.35) : .clear, radius: bright ? 6 : 3)
            .onChange(of: on, initial: true) { _, on in
                bright = false
                guard on, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { bright = true }
            }
    }
}

/// A hairline under a tab: how much of the tightest limit is left. Empty track without a reading.
private struct LeftLine: View {
    let fraction: Double?
    let color: Color
    let track: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(track.opacity(fraction == nil ? 0 : 0.16))
                if let fraction {
                    Capsule().fill(color).frame(width: max(geo.size.width * min(max(fraction, 0), 1), 2))
                }
            }
        }
        .frame(width: 34, height: 2)
        .animation(.smooth(duration: 0.5), value: fraction)
        .accessibilityHidden(true)
    }
}
