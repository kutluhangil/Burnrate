import AppKit
import SwiftUI

/// Design tokens: Pulse's frosted panel proportions with a warm charcoal wash instead of blue.
public enum Theme {
    public static let panelWidth: CGFloat = 340
    public static let panelRadius: CGFloat = 20
    static let padding: CGFloat = 14
    static let gap: CGFloat = 10
    static let tileRadius: CGFloat = 13

    static let tintTop = Color(red: 0.24, green: 0.18, blue: 0.15).opacity(0.80)
    static let tintMid = Color(red: 0.12, green: 0.10, blue: 0.09).opacity(0.86)
    static let tintBottom = Color(red: 0.05, green: 0.05, blue: 0.05).opacity(0.92)

    static let tileFill = Color.white.opacity(0.06)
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
        .environment(\.colorScheme, .dark)
    }
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}
