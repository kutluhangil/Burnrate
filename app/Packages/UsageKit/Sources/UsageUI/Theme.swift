import AppKit
import SwiftUI

/// Design tokens: a solid night surface in Vice City dusk tones (GTA VI cover art) under cards
/// that each glow in their own colour, neon pink highlights and pool-aqua "live". The surface is
/// opaque, as in glow-widgets: nothing of the desktop shows through.
public enum Theme {
    public static let panelWidth: CGFloat = 340
    public static let panelRadius: CGFloat = 22
    static let padding: CGFloat = 14
    static let gap: CGFloat = 9
    static let tileRadius: CGFloat = 16

    // Palette (web research, 2026-12-08; docs/PLAN-v0.5.0-burnrate.md Faz 5).
    static let neonPink = Color(hex: 0xFF2D95)
    static let sunset = Color(hex: 0xFF7A2F)
    static let coral = Color(hex: 0xFF6F61)
    static let ocean = Color(hex: 0x00B5AD)
    static let aqua = Color(hex: 0x5CE1E6)
    static let lilac = Color(hex: 0xC3A6FF)
    static let pastelYellow = Color(hex: 0xFFE98A)
    static let nightBlue = Color(hex: 0x141B4D)

    /// Panel surface, top to bottom: dusk plum, violet night, deep night blue. Fully opaque.
    static let tintTop = Color(hex: 0x2B1436)
    static let tintMid = Color(hex: 0x181331)
    static let tintBottom = Color(hex: 0x0B0D22)

    /// The opaque surface behind the panel and Settings.
    static let surface = LinearGradient(stops: [.init(color: tintTop, location: 0), .init(color: tintMid, location: 0.42),
                                                .init(color: tintBottom, location: 1)],
                                        startPoint: .top, endPoint: .bottom)
    /// Neon pink for tile icons and highlights.
    static let accent = neonPink
    static let border = Color.white.opacity(0.16)
    /// Over budget.
    static let over = Color(hex: 0xFF4D6D)
    /// The logo's gradient: pink, sunset orange, lilac.
    static let brand = LinearGradient(colors: [neonPink, sunset, lilac], startPoint: .leading, endPoint: .trailing)

    static let tileFill = Color.white.opacity(0.06)
    static let tileStroke = Color.white.opacity(0.07)
    static let chipFill = Color.white.opacity(0.12)
    static let track = Color.white.opacity(0.14)
    static let secondary = Color(white: 0.97).opacity(0.66)
    static let tertiary = Color(white: 0.97).opacity(0.44)
    static let ink = Color(white: 0.98)
    static let live = aqua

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
        case "claude": NSColor(hex: 0xFF8A5C)      // Claude's orange, lit like a neon sign
        case "codex": NSColor(hex: 0x9D8CFF)       // violet
        case "antigravity": NSColor(hex: 0x4FE3B8) // mint
        case "gemini": NSColor(hex: 0x6FB6FF)      // sky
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

/// A card's own gradient, as in glow-widgets: each card glows in a different Vice City tone.
enum CardStyle {
    case sunset, ocean, dusk, night, coral, mint

    /// The card's surface, as in glow-widgets: an opaque colour that glows from the upper left
    /// and deepens to a dark edge. No white haze, so it reads as lit colour rather than glass.
    var fill: RadialGradient {
        let hex: [UInt32] = switch self { // core, middle, edge
        case .sunset: [0xE8417E, 0x8E2457, 0x2A1035]
        case .ocean: [0x0F8FA3, 0x0F4F73, 0x0B1633]
        case .dusk: [0x7A45C4, 0x3F2380, 0x150F35]
        case .night: [0x2F45A8, 0x1A2463, 0x0B1030]
        case .coral: [0xE0603E, 0x8A2E3E, 0x24112E]
        case .mint: [0x14A08C, 0x0F5A5E, 0x0A1F2C]
        }
        return RadialGradient(stops: [.init(color: Color(hex: hex[0]), location: 0), .init(color: Color(hex: hex[1]), location: 0.45),
                                      .init(color: Color(hex: hex[2]), location: 1)],
                              center: UnitPoint(x: 0.2, y: 0), startRadius: 0, endRadius: 330)
    }

    /// The card's light: icons, the breathing glow and the line that draws itself.
    var glow: Color {
        switch self {
        case .sunset: Theme.pastelYellow
        case .ocean: Theme.aqua
        case .dusk: Theme.lilac
        case .night: Theme.aqua
        case .coral: Theme.sunset
        case .mint: Color(hex: 0x7CF5D2)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

public extension View {
    /// The panel's card: opaque night surface, a hairline light along the top edge and a soft border.
    func surfacePanel(cornerRadius: CGFloat = Theme.panelRadius) -> some View {
        background(Theme.surface)
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.18), Theme.border.opacity(0.5)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 0.6))
            .environment(\.colorScheme, .dark)
    }
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}
