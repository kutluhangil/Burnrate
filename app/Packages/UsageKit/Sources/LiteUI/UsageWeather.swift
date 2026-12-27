import AppKit
import UsageCore

/// How an hour or a day compares with this user's usual one, told as weather: nothing used is a
/// clear sky, far past the usual is a storm.
public enum UsageWeather: Int, CaseIterable, Sendable, Comparable {
    case clear, light, steady, busy, heavy

    public static func < (a: UsageWeather, b: UsageWeather) -> Bool { a.rawValue < b.rawValue }

    /// `typical` is the user's median; with none yet, any use counts as steady.
    public init(value: Double, typical: Double) {
        guard value > 0 else { self = .clear; return }
        guard typical > 0 else { self = .steady; return }
        switch value / typical {
        case ..<0.5: self = .light
        case ..<1.25: self = .steady
        case ..<2.5: self = .busy
        default: self = .heavy
        }
    }

    var word: String {
        switch self {
        case .clear: L("Calm")
        case .light: L("Light")
        case .steady: L("Steady")
        case .busy: L("Busy")
        case .heavy: L("Stormy")
        }
    }

    /// The scene for the sky. Sessions at work bring wind, so the clouds hurry and gusts cross.
    func sky(working: Int) -> Sky {
        var sky = switch self {
        case .clear: Sky(birds: 2)
        case .light: Sky(clouds: [.init(x: 0.18, y: 0.24, size: 3), .init(x: 0.62, y: 0.42, size: 5)])
        case .steady: Sky(clouds: [.init(x: 0.1, y: 0.24, size: 4), .init(x: 0.45, y: 0.4, size: 5, dark: true),
                                   .init(x: 0.8, y: 0.2, size: 4), .init(x: 0.65, y: 0.62, size: 3)], overcast: true)
        case .busy: Sky(clouds: [.init(x: 0.22, y: 0.2, size: 5, dark: true), .init(x: 0.68, y: 0.3, size: 5, dark: true)],
                        overcast: true, rain: 0.6)
        case .heavy: Sky(clouds: [.init(x: 0.12, y: 0.18, size: 6, dark: true), .init(x: 0.52, y: 0.24, size: 6, dark: true),
                                  .init(x: 0.92, y: 0.14, size: 5, dark: true)], overcast: true, rain: 1, thunder: true, wind: 0.2)
        }
        if working > 0 { sky.wind = min(sky.wind + 0.15 + Double(working) * 0.15, 1) }
        return sky
    }

    /// The small glyph; a clear or light night draws the moon.
    func glyph(hour: Double) -> DotGlyph {
        let day = Sky.isDay(hour)
        return switch self {
        case .clear: day ? .sun : .moon
        case .light: day ? .partly : .partlyNight
        case .steady: .cloud
        case .busy: .rain
        case .heavy: .storm
        }
    }
}

/// A small picture in dots, one letter per ink.
struct DotGlyph: Equatable, Sendable {
    let rows: [String]

    static let inks: [Character: SkyLayer] = ["S": .sun, "M": .moon, "C": .cloud, "D": .cloudDark, "R": .rain, "Z": .bolt]

    static let sun = DotGlyph(rows: ["...S...", ".S...S.", "..SSS..", "S.SSS.S", "..SSS..", ".S...S.", "...S..."])
    static let moon = DotGlyph(rows: ["..MMM..", ".MM....", "MM.....", "MM.....", "MM.....", ".MM....", "..MMM.."])
    static let partly = DotGlyph(rows: ["S.S....", ".SSS...", "SSSCC..", ".SCCCC.", "CCCCCCC", ".CCCCC.", "......."])
    static let partlyNight = DotGlyph(rows: ["MM.....", "M......", "M..CC..", "MMCCCC.", "CCCCCCC", ".CCCCC.", "......."])
    static let cloud = DotGlyph(rows: [".......", "..CC...", ".CCCCC.", "CCCCCCC", "CCCCCCC", ".CCCCC.", "......."])
    static let rain = DotGlyph(rows: ["..DD...", ".DDDDD.", "DDDDDDD", ".DDDDD.", ".......", ".R.R.R.", "R.R.R.."])
    static let storm = DotGlyph(rows: ["..DD...", ".DDDDD.", "DDDDDDD", "..Z...R", ".ZZ..R.", "..Z....", ".Z....."])
}

/// The menu bar picture: this hour's weather as a template image.
public enum MenuGlyph {
    @MainActor public static func image(snapshot: Snapshot?, at now: Date, calendar: Calendar = .current) -> NSImage {
        let weather = LiteBoard(snapshot: snapshot, measure: .cost, at: now, calendar: calendar).now
        let glyph = weather.glyph(hour: Double(calendar.component(.hour, from: now)))
        let image = NSImage(size: NSSize(width: 15, height: 15), flipped: true) { _ in
            NSColor.black.setFill()
            for (y, row) in glyph.rows.enumerated() {
                for (x, letter) in row.enumerated() where letter != "." {
                    NSRect(x: Double(x) * 2 + 0.5, y: Double(y) * 2 + 0.5, width: 1.5, height: 1.5).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = weather.word
        return image
    }
}
