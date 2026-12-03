import AppKit

/// Menu bar characters, drawn procedurally so they stay crisp and follow the menu bar's
/// light or dark appearance. `phase` runs 0..<1 per loop; `hop` is 0…1 during the
/// finished-turn jump. Nothing animates (and no timer runs) while no AI is working.
public struct SpriteState: Sendable {
    public var phase: Double
    public var hop: Double
    public var working: Bool
    public var accent: NSColor

    public init(phase: Double = 0, hop: Double = 0, working: Bool = false, accent: NSColor = .labelColor) {
        self.phase = phase
        self.hop = hop
        self.working = working
        self.accent = accent
    }
}

public enum MenuBarSprites {
    public static let size = NSSize(width: 18, height: 18)

    public static func draw(_ kind: Mascot, _ s: SpriteState, in rect: NSRect) {
        switch kind {
        case .bit: bit(s.phase, s.hop, s.working, s.accent, rect)
        case .orbit: orbit(s.phase, s.hop, s.working, s.accent, rect)
        case .bars: bars(s.phase, s.hop, s.working, s.accent, rect)
        case .none: break
        }
    }

    // MARK: Bit: a 12×12 pixel robot. Walks while working, blinks its antenna, hops when done.

    /// Rows top to bottom. `#` outline, `o` accent (antenna, eyes), `=` accent chest light.
    private static let head = [
        "......o.....",
        "......#.....",
        "...######...",
        "..#......#..",
        "..#.o..o.#..",
        "..#......#..",
        "...######...",
        "..#.====.#..",
        "..#......#..",
        "...######...",
    ]
    private static let legsA = ["...#....#...", "..##....##.."]
    private static let legsB = ["....#..#....", "...##..##..."]

    private static func bit(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let px: CGFloat = 1.4
        let w = px * 12
        let stepFrame = working && Int(phase * 4) % 2 == 1
        let bob: CGFloat = stepFrame ? px : 0
        let jump = CGFloat(sin(hop * .pi)) * 4
        let origin = NSPoint(x: r.midX - w / 2, y: r.minY + jump + bob * 0.5)
        let rows = head + (stepFrame ? legsB : legsA)
        let blinkOff = working && Int(phase * 8) % 4 == 3

        for (rowIndex, row) in rows.enumerated() {
            for (col, ch) in row.enumerated() where ch != "." {
                let y = origin.y + CGFloat(rows.count - 1 - rowIndex) * px
                let isLeg = rowIndex >= head.count
                let cell = NSRect(x: origin.x + CGFloat(col) * px, y: isLeg ? y - bob * 0.5 : y, width: px, height: px)
                switch ch {
                case "o":
                    let isAntenna = rowIndex == 0
                    (isAntenna && blinkOff ? accent.withAlphaComponent(0.25) : accent).setFill()
                case "=":
                    (working ? accent : ink.withAlphaComponent(0.45)).setFill()
                default:
                    ink.setFill()
                }
                cell.fill()
            }
        }
    }

    // MARK: Orbit: a moon circling a planet.

    private static func orbit(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(hop * .pi)) * 3)
        let ring = NSBezierPath(ovalIn: NSRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14))
        ring.lineWidth = 1
        ink.withAlphaComponent(0.35).setStroke()
        ring.stroke()
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)).fill()
        let angle = (working ? phase : 0.125) * 2 * .pi
        let moon = NSPoint(x: c.x + 7 * CGFloat(cos(angle)), y: c.y + 7 * CGFloat(sin(angle)))
        accent.setFill()
        NSBezierPath(ovalIn: NSRect(x: moon.x - 2.2, y: moon.y - 2.2, width: 4.4, height: 4.4)).fill()
    }

    // MARK: Bars: a small equalizer.

    private static func bars(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let lift = CGFloat(sin(hop * .pi)) * 3
        let rest = [0.45, 0.7, 0.55, 0.35]
        for i in 0..<4 {
            let t = (phase + Double(i) * 0.23) * 2 * .pi
            let level = working ? 0.35 + 0.65 * abs(sin(t)) : rest[i]
            let bar = NSRect(x: r.midX - 7.5 + CGFloat(i) * 4, y: r.minY + 2 + lift, width: 3, height: CGFloat(level) * 13)
            (working ? accent : ink).setFill()
            NSBezierPath(roundedRect: bar, xRadius: 1.2, yRadius: 1.2).fill()
        }
    }
}

/// Builds the status item image: character plus optional text.
public enum MenuBarRenderer {
    public static func image(kind: Mascot, state: SpriteState, text: String?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let textSize = text.map { ($0 as NSString).size(withAttributes: attrs) } ?? .zero
        // With no character and no text, Bit still shows so the item never disappears.
        let drawn: Mascot = (kind == .none && text == nil) ? .bit : kind
        let spriteWidth = drawn == .none ? 0 : MenuBarSprites.size.width
        let gap: CGFloat = (text != nil && drawn != .none) ? 4 : 0
        let size = NSSize(width: spriteWidth + gap + ceil(textSize.width), height: MenuBarSprites.size.height)
        let image = NSImage(size: size, flipped: false) { rect in
            if drawn != .none {
                MenuBarSprites.draw(drawn, state, in: NSRect(x: 0, y: 0, width: spriteWidth, height: rect.height))
            }
            if let text {
                (text as NSString).draw(at: NSPoint(x: spriteWidth + gap, y: (rect.height - textSize.height) / 2),
                                        withAttributes: attrs)
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
