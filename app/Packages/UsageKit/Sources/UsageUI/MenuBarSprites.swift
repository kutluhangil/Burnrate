import AppKit

/// Menu bar characters, drawn procedurally so they stay crisp and follow the menu bar's
/// light or dark appearance. `phase` runs 0..<1 per loop; `hop` is 0…1 during the
/// finished-turn jump. Nothing animates (and no timer runs) while no AI is working.
public struct SpriteState: Sendable {
    public var phase: Double
    public var hop: Double
    public var working: Bool
    public var accent: NSColor
    public var provider: String

    public init(phase: Double = 0, hop: Double = 0, working: Bool = false, accent: NSColor = .labelColor, provider: String = "claude") {
        self.phase = phase
        self.hop = hop
        self.working = working
        self.accent = accent
        self.provider = provider
    }
}

public enum MenuBarSprites {
    public static let size = NSSize(width: 18, height: 18)

    public static func draw(_ kind: Mascot, _ s: SpriteState, in rect: NSRect) {
        switch kind.resolved(for: s.provider) {
        case .bit: bit(s.phase, s.hop, s.working, s.accent, rect)
        case .unicode: unicode(s.phase, s.hop, s.working, s.accent, rect)
        case .helix: helix(s.phase, s.hop, s.working, s.accent, rect)
        case .levitate: levitate(s.phase, s.hop, s.working, s.accent, rect)
        case .spark: spark(s.phase, s.hop, s.working, s.accent, rect)
        case .orbit: orbit(s.phase, s.hop, s.working, s.accent, rect)
        case .bars: bars(s.phase, s.hop, s.working, s.accent, rect)
        case .auto, .none: break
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
        let blinkOff = working && Int(phase * 4) == 3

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

    // MARK: Unicode: 6-stage ping-pong starburst (· ✢ ✳ ✶ ✻ ✽) drawn as vectors.

    private static let unicodeFrames = [0, 1, 2, 3, 4, 5, 4, 3, 2, 1]

    private struct UnicodeSpec {
        let count: Int
        let len: CGFloat
        let altLen: CGFloat
        let width: CGFloat
        let core: CGFloat
    }

    private static let unicodeSpecs: [UnicodeSpec] = [
        UnicodeSpec(count: 0, len: 0, altLen: 0, width: 0, core: 1.8),
        UnicodeSpec(count: 4, len: 4.6, altLen: 4.6, width: 1.5, core: 0),
        UnicodeSpec(count: 6, len: 6.0, altLen: 6.0, width: 1.35, core: 0),
        UnicodeSpec(count: 8, len: 6.8, altLen: 4.8, width: 1.3, core: 0),
        UnicodeSpec(count: 8, len: 7.2, altLen: 7.2, width: 1.65, core: 1.8),
        UnicodeSpec(count: 12, len: 7.6, altLen: 6.0, width: 1.3, core: 2.0),
    ]

    private static func unicode(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let col = working ? accent : ink
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(hop * .pi)) * 3)
        let idx = min(max(Int(phase * Double(unicodeFrames.count)), 0), unicodeFrames.count - 1)
        let step = hop > 0.1 ? 5 : (working ? unicodeFrames[idx] : 3)
        let rot = working ? phase * (.pi / 3) : 0

        if step == 0 {
            col.setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - 1.8, y: c.y - 1.8, width: 3.6, height: 3.6)).fill()
            return
        }

        let spec = unicodeSpecs[step]
        col.setStroke()
        for i in 0..<spec.count {
            let angle = rot + Double(i) * (2 * .pi / Double(spec.count))
            let radius = i.isMultiple(of: 2) ? spec.len : spec.altLen
            let path = NSBezierPath()
            path.lineWidth = spec.width
            path.lineCapStyle = .round
            path.move(to: c)
            path.line(to: NSPoint(x: c.x + radius * CGFloat(cos(angle)), y: c.y + radius * CGFloat(sin(angle))))
            path.stroke()
        }
        if spec.core > 0 {
            col.setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - spec.core, y: c.y - spec.core, width: spec.core * 2, height: spec.core * 2)).fill()
        }
    }

    // MARK: Helix: twin tilted orbits with opposing nodes (Codex).

    private static func helix(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(hop * .pi)) * 3)
        let spin = working ? phase * 2 * .pi : 0
        let rx: CGFloat = 7.0
        let ry: CGFloat = 3.3

        for tilt in [Double.pi / 6, -Double.pi / 6] {
            let ring = NSBezierPath()
            ring.lineWidth = 1.15
            for s in 0...32 {
                let t = Double(s) / 32.0 * 2 * .pi
                let px = rx * CGFloat(cos(t))
                let py = ry * CGFloat(sin(t))
                let a = tilt + spin * 0.25
                let pt = NSPoint(
                    x: c.x + px * CGFloat(cos(a)) - py * CGFloat(sin(a)),
                    y: c.y + px * CGFloat(sin(a)) + py * CGFloat(cos(a))
                )
                if s == 0 { ring.move(to: pt) } else { ring.line(to: pt) }
            }
            ring.close()
            ink.withAlphaComponent(working ? 0.45 : 0.75).setStroke()
            ring.stroke()
        }

        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - 1.7, y: c.y - 1.7, width: 3.4, height: 3.4)).fill()

        let nodeCol = working ? accent : ink
        nodeCol.setFill()
        for (idx, tilt) in [Double.pi / 6, -Double.pi / 6].enumerated() {
            let t = (working ? phase : 0.125) * 2 * .pi + (idx == 1 ? .pi : 0)
            let px = rx * CGFloat(cos(t))
            let py = ry * CGFloat(sin(t))
            let a = tilt + spin * 0.25
            let node = NSPoint(
                x: c.x + px * CGFloat(cos(a)) - py * CGFloat(sin(a)),
                y: c.y + px * CGFloat(sin(a)) + py * CGFloat(cos(a))
            )
            NSBezierPath(ovalIn: NSRect(x: node.x - 2.0, y: node.y - 2.0, width: 4.0, height: 4.0)).fill()
        }
    }

    // MARK: Levitate: floating prism above a gravity ring (Antigravity).

    private static func levitate(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let jump = CGFloat(sin(hop * .pi)) * 3
        let floatY = working ? CGFloat(sin(phase * 2 * .pi)) * 1.8 : 0

        let ring = NSBezierPath(ovalIn: NSRect(x: r.midX - 6.0, y: r.minY + 1.8, width: 12.0, height: 3.2))
        ring.lineWidth = 1.2
        ink.withAlphaComponent(0.45).setStroke()
        ring.stroke()

        let cy = r.midY + 1.4 + floatY + jump
        let prism = NSBezierPath()
        prism.move(to: NSPoint(x: r.midX, y: cy + 5.6))
        prism.line(to: NSPoint(x: r.midX + 4.8, y: cy - 0.8))
        prism.line(to: NSPoint(x: r.midX, y: cy - 3.6))
        prism.line(to: NSPoint(x: r.midX - 4.8, y: cy - 0.8))
        prism.close()
        (working ? accent : ink).setFill()
        prism.fill()

        if working {
            for (dx, offset) in [(-5.8 as CGFloat, 0.0), (5.8 as CGFloat, 0.5)] {
                let p = (phase + offset).truncatingRemainder(dividingBy: 1)
                let py = r.minY + 3.2 + CGFloat(p) * 11.5
                accent.withAlphaComponent(CGFloat(1 - p) * 0.9).setFill()
                NSBezierPath(ovalIn: NSRect(x: r.midX + dx - 1.1, y: py - 1.1, width: 2.2, height: 2.2)).fill()
            }
        }
    }

    // MARK: Spark: 4-point star with corner glints (Gemini).

    private static func spark(_ phase: Double, _ hop: Double, _ working: Bool, _ accent: NSColor, _ r: NSRect) {
        let ink = NSColor.labelColor
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(hop * .pi)) * 3)
        let pulse = working ? 0.72 + 0.28 * abs(sin(phase * .pi)) : 0.85
        let tilt = working ? sin(phase * 2 * .pi) * 0.22 : 0
        let col = working ? accent : ink

        drawStar4(center: c, radius: 7.4 * CGFloat(pulse), inner: 2.1 * CGFloat(pulse), angle: tilt, color: col)

        if working {
            let a1 = 0.25 + 0.75 * abs(sin(phase * 2 * .pi))
            let a2 = 0.25 + 0.75 * abs(cos(phase * 2 * .pi))
            drawStar4(center: NSPoint(x: c.x + 5.2, y: c.y + 5.2), radius: 2.3, inner: 0.7, angle: 0,
                      color: accent.withAlphaComponent(CGFloat(a1)))
            drawStar4(center: NSPoint(x: c.x - 5.2, y: c.y - 5.2), radius: 2.0, inner: 0.6, angle: 0,
                      color: accent.withAlphaComponent(CGFloat(a2)))
        }
    }

    private static func drawStar4(center c: NSPoint, radius: CGFloat, inner: CGFloat, angle: Double, color: NSColor) {
        let path = NSBezierPath()
        for i in 0..<8 {
            let rad = angle + Double(i) * (.pi / 4)
            let len = i.isMultiple(of: 2) ? radius : inner
            let pt = NSPoint(x: c.x + len * CGFloat(cos(rad)), y: c.y + len * CGFloat(sin(rad)))
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        path.close()
        color.setFill()
        path.fill()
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
