import AppKit
import SwiftUI

/// Design tokens: Pulse's frosted panel and tiles, washed in ember orange that sinks into black.
public enum Theme {
    public static let panelWidth: CGFloat = 340
    public static let panelRadius: CGFloat = 20
    static let padding: CGFloat = 14
    static let gap: CGFloat = 10
    static let tileRadius: CGFloat = 13

    static let tintTop = Color(red: 0.47, green: 0.24, blue: 0.10).opacity(0.80)
    static let tintMid = Color(red: 0.17, green: 0.10, blue: 0.06).opacity(0.88)
    static let tintBottom = Color(red: 0.05, green: 0.04, blue: 0.035).opacity(0.94)
    /// Ember orange for tile icons and highlights.
    static let accent = Color(red: 1.0, green: 0.62, blue: 0.30)
    static let border = Color.white.opacity(0.14)
    /// Over budget.
    static let over = Color(red: 1.0, green: 0.42, blue: 0.38)

    static let tileFill = Color.white.opacity(0.06)
    static let tileStroke = Color.white.opacity(0.05)
    static let chipFill = Color.white.opacity(0.10)
    static let track = Color.white.opacity(0.12)
    static let secondary = Color(white: 0.96).opacity(0.62)
    static let tertiary = Color(white: 0.96).opacity(0.40)
    static let ink = Color(white: 0.96)
    static let live = Color(red: 0.40, green: 0.84, blue: 0.62)

    static let bigNumber = Font.system(size: 34, weight: .bold, design: .rounded).monospacedDigit()
    static let caption = Font.system(size: 11.5, weight: .medium).monospacedDigit()
    static let row = Font.system(size: 12.5, weight: .semibold)
    static let rowValue = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let small = Font.system(size: 10.5, weight: .medium).monospacedDigit()
    static let title = Font.system(size: 11.5, weight: .medium)
    static let chip = Font.system(size: 10.5, weight: .semibold).monospacedDigit()

    /// Springs shared by the panel and settings, so everything moves alike.
    static let openSpring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    static let barSpring = Animation.spring(response: 0.55, dampingFraction: 0.72)

    /// Provider colours (dots, bars, the menu bar character in provider mode).
    public static func providerColor(_ id: String) -> Color { Color(nsColor: providerNSColor(id)) }

    public static func providerNSColor(_ id: String) -> NSColor {
        switch id {
        case "claude": NSColor(red: 0.851, green: 0.467, blue: 0.341, alpha: 1)      // #D97757
        case "codex": NSColor(red: 0.478, green: 0.549, blue: 1.0, alpha: 1)         // #7A8CFF
        case "antigravity": NSColor(red: 0.373, green: 0.749, blue: 0.478, alpha: 1) // #5FBF7A
        case "gemini": NSColor(red: 0.42, green: 0.66, blue: 1.0, alpha: 1)
        default: .secondaryLabelColor
        }
    }

    public static func providerName(_ id: String) -> String {
        switch id {
        case "claude": "Claude"
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "gemini": "Gemini CLI"
        default: id.capitalized
        }
    }

    public static let providerIDs = ["claude", "codex", "antigravity", "gemini"]
}

/// Frosted backdrop: behind-window blur under the warm wash.
public struct FrostedBackground: NSViewRepresentable {
    public init() {}

    public func makeNSView(context _: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }

    public func updateNSView(_: NSVisualEffectView, context _: Context) {}
}

public extension View {
    func frostedPanel(cornerRadius: CGFloat = Theme.panelRadius) -> some View {
        background {
            ZStack {
                FrostedBackground()
                LinearGradient(stops: [.init(color: Theme.tintTop, location: 0), .init(color: Theme.tintMid, location: 0.45),
                                       .init(color: Theme.tintBottom, location: 1)], startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(Theme.border, lineWidth: 0.5))
        .environment(\.colorScheme, .dark)
    }
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}
