import AppKit
import SwiftUI

/// Shared sizes, fonts and colours. The look itself is DotTiles (`Dot`, DotTiles.swift): a sand
/// panel, black glass tiles and white ink. These names are what the tiles use for their ink.
public enum Theme {
    public static let panelWidth: CGFloat = 360
    public static let panelRadius: CGFloat = 22
    static let padding: CGFloat = 14
    static let gap: CGFloat = 10
    static let tileRadius: CGFloat = Dot.tileRadius

    /// The opaque ground behind the panel and Settings.
    static let surface = Dot.sand
    /// Controls inside tiles (toggles, links).
    static let accent = Color(hex: 0x4FC3D1)
    /// Over budget, a limit nearly used up.
    static let over = Dot.over
    /// Something happening now (a working session, an update found).
    static let live = Color(hex: 0x4FC3D1)

    static let chipFill = Color.white.opacity(0.12)
    static let tileStroke = Color.white.opacity(0.1)
    static let track = Color.white.opacity(0.14)
    static let ink = Dot.ink
    static let secondary = Dot.ink2
    static let tertiary = Color.white.opacity(0.5)

    static let caption = Font.system(size: 11.5).monospacedDigit()
    static let row = Dot.row
    static let rowValue = Dot.rowValue
    static let small = Dot.small
    static let title = Dot.label
    static let chip = Font.system(size: 10.5, weight: .medium).monospacedDigit()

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
        case "copilot": NSColor(hex: 0xF2C14E)     // gold
        default: .secondaryLabelColor
        }
    }

    /// A project's name as the panel shows it: sessions run in the home folder read "Home folder", not "~".
    static func projectName(_ name: String) -> String {
        name == "~" ? L("Home folder") : name
    }

    public static func providerName(_ id: String) -> String {
        switch id {
        case "claude": "Claude"
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "gemini": "Gemini CLI"
        case "copilot": "Copilot"
        default: id.capitalized
        }
    }

    public static let providerIDs = ["claude", "codex", "antigravity", "gemini", "copilot"]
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

/// One language's strings in place of the system's; set only by the media renders.
nonisolated(unsafe) var localizationOverride: Bundle?

/// This package's compiled strings for one language ("tr"), or nil.
func languageBundle(_ lang: String) -> Bundle? {
    Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:))
}

/// Localized string from this package's catalog.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: localizationOverride ?? .module)
}
