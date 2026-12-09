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
/// page on sand. Each tool's tab carries its colour, a hairline of the limit it has left, and a
/// breathing dot while it works.
struct PanelTabs: View {
    @Binding var selection: String
    /// Fraction left of each tool's tightest reading.
    let left: [String: Double]
    let working: Set<String>
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PanelPage.all, id: \.self) { page in
                let on = selection == page
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { selection = page }
                } label: {
                    label(page, on: on)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if on { Capsule().fill(Dot.sand).matchedGeometryEffect(id: "tab", in: ns) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(help(page))
                .accessibilityLabel(page == PanelPage.overview ? L("Overview") : Theme.providerName(page))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Dot.glass, in: .capsule)
        .overlay(Capsule().strokeBorder(Dot.hairline, lineWidth: 0.5))
        .shadow(color: Dot.shadow.opacity(0.6), radius: 8, y: 6)
    }

    private func label(_ page: String, on: Bool) -> some View {
        let ink = on ? Dot.sandInk : Dot.ink
        return VStack(spacing: 3) {
            HStack(spacing: 5) {
                if page == PanelPage.overview {
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 9, weight: .semibold))
                } else {
                    TabDot(color: Theme.providerColor(page), breathing: working.contains(page))
                }
                Text(verbatim: page == PanelPage.overview ? L("Overview") : Theme.providerName(page))
                    .font(.system(size: 11.5, weight: on ? .medium : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ink)
            LeftLine(fraction: page == PanelPage.overview ? nil : left[page],
                     color: page == PanelPage.overview ? ink : Theme.providerColor(page), track: ink)
        }
        .padding(.horizontal, 4)
    }

    private func help(_ page: String) -> String {
        guard page != PanelPage.overview else { return L("Every tool, this Mac and Docker") }
        guard let f = left[page] else { return L("\(Theme.providerName(page)): no limit reading") }
        return L("\(Theme.providerName(page)): \(String(Int((f * 100).rounded())))% left of the tightest limit")
    }
}

/// The tool's dot; it breathes while the tool works.
private struct TabDot: View {
    let color: Color
    let breathing: Bool
    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle().fill(color).frame(width: 6, height: 6)
            .shadow(color: breathing ? color.opacity(bright ? 1 : 0.3) : .clear, radius: bright ? 5 : 2)
            .scaleEffect(breathing && bright ? 1.25 : 1)
            .onChange(of: breathing, initial: true) { _, on in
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
