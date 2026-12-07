import AppKit

private typealias Shapes = MenuBarSpriteShapes

/// Procedural vector characters (`unicode`, `helix`, `levitate`, `spark`, `orbit`) in an 18×18 canvas.
enum MenuBarVectorSprites {
    private static let unicodeFrames = [0, 1, 2, 3, 4, 5, 4, 3, 2, 1]

    private struct UnicodeSpec {
        let count: Int
        let len: CGFloat
        let altLen: CGFloat
        let halfW: CGFloat
        let altHalfW: CGFloat
        let coreGleam: CGFloat
    }

    private static let unicodeSpecs: [UnicodeSpec] = [
        UnicodeSpec(count: 0, len: 0, altLen: 0, halfW: 0, altHalfW: 0, coreGleam: 0),
        UnicodeSpec(count: 8, len: 5.6, altLen: 2.7, halfW: 1.05, altHalfW: 0.55, coreGleam: 0),
        UnicodeSpec(count: 6, len: 6.6, altLen: 5.4, halfW: 0.95, altHalfW: 0.78, coreGleam: 0),
        UnicodeSpec(count: 8, len: 7.4, altLen: 5.0, halfW: 0.95, altHalfW: 0.70, coreGleam: 0),
        UnicodeSpec(count: 10, len: 7.7, altLen: 6.0, halfW: 0.86, altHalfW: 0.68, coreGleam: 1.0),
        UnicodeSpec(count: 12, len: 8.0, altLen: 6.4, halfW: 0.80, altHalfW: 0.64, coreGleam: 1.1),
    ]

    // MARK: Unicode — tapered starburst (· ✢ ✳ ✶ ✻ ✽)

    static func unicode(_ s: SpriteState, in r: NSRect) {
        let col = s.working ? s.accent : NSColor.labelColor
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(s.hop * .pi)) * 2.4)
        let idx = min(max(Int(s.phase * Double(unicodeFrames.count)), 0), unicodeFrames.count - 1)
        let step = s.hop > 0.1 ? 5 : (s.working ? unicodeFrames[idx] : 3)
        let rot = s.working ? -s.phase * (.pi / 3) : 0

        if step == 0 {
            Shapes.ring(center: c, radius: 3.8, lineWidth: 0.7, color: col.withAlphaComponent(0.30))
            Shapes.disc(center: c, radius: 2.0, color: col)
            return
        }

        let spec = unicodeSpecs[step]
        for i in 0..<spec.count {
            let angle = rot + Double(i) * (2 * .pi / Double(spec.count))
            let even = i.isMultiple(of: 2)
            let rayColor = (step == 1 && !even) ? col.withAlphaComponent(0.62) : col
            Shapes.taperedRay(
                center: c,
                angle: angle,
                length: even ? spec.len : spec.altLen,
                halfWidth: even ? spec.halfW : spec.altHalfW,
                color: rayColor
            )
        }
        if spec.coreGleam > 0 {
            let gleamAlpha: CGFloat = s.working ? (step == 5 ? 0.42 : 0.35) : 0.18
            Shapes.disc(center: c, radius: spec.coreGleam, color: NSColor.white.withAlphaComponent(gleamAlpha))
        }
    }

    // MARK: Helix — 3D tilted double helix (Codex)

    private struct HelixBead {
        let point: NSPoint
        let depth: Double
    }

    static func helix(_ s: SpriteState, in r: NSRect) {
        let ink = NSColor.labelColor
        let col = s.working ? s.accent : ink
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(s.hop * .pi)) * 2.2)
        let base = (s.working ? s.phase : 0.4) * 2 * .pi
        let tilt = 0.38
        let amp = 4.6

        func project(_ x: Double, _ u: Double) -> NSPoint {
            NSPoint(x: c.x + CGFloat(x * cos(tilt) - u * sin(tilt)), y: c.y + CGFloat(x * sin(tilt) + u * cos(tilt)))
        }

        let strandPts = (0...20).map { step -> (NSPoint, NSPoint) in
            let frac = Double(step) / 20.0
            let theta = base + frac * 5.0 * 0.78
            let u = -5.8 + frac * 11.6
            let x = amp * cos(theta)
            return (project(x, u), project(-x, u))
        }

        var beads: [HelixBead] = []
        for level in 0..<5 {
            let frac = Double(level) / 4.0
            let theta = base + frac * 5.0 * 0.78
            let x = amp * cos(theta)
            let z = sin(theta)
            let pA = project(x, -5.8 + frac * 11.6)
            let pB = project(-x, -5.8 + frac * 11.6)
            beads.append(contentsOf: [HelixBead(point: pA, depth: z), HelixBead(point: pB, depth: -z)])
            let rungAlpha = min(0.45, abs(z) * 0.55)
            if rungAlpha > 0.08 {
                Shapes.line(pA, pB, width: 0.95, color: ink.withAlphaComponent(CGFloat(rungAlpha)))
            }
        }

        drawBackbone(strandPts.map(\.0), color: col.withAlphaComponent(0.35))
        drawBackbone(strandPts.map(\.1), color: col.withAlphaComponent(0.35))
        drawHelixBeads(beads, color: col)
    }

    private static func drawHelixBeads(_ beads: [HelixBead], color: NSColor) {
        for bead in beads.sorted(by: { $0.depth < $1.depth }) {
            let radius = CGFloat(bead.depth < 0 ? 1.05 + 0.45 * (bead.depth + 1) : 1.50 + 0.50 * bead.depth)
            let alpha = CGFloat(bead.depth < 0 ? 0.28 + 0.30 * (bead.depth + 1) : 1.0)
            Shapes.disc(center: bead.point, radius: radius, color: color.withAlphaComponent(alpha))
            if bead.depth > 0.35 {
                let gleam = NSPoint(x: bead.point.x - 0.35, y: bead.point.y + 0.35)
                Shapes.disc(center: gleam, radius: 0.45, color: NSColor.white.withAlphaComponent(0.55))
            }
        }
    }

    private static func drawBackbone(_ points: [NSPoint], color: NSColor) {
        guard let first = points.first else { return }
        let path = NSBezierPath()
        path.lineWidth = 0.95
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        path.move(to: first)
        for pt in points.dropFirst() { path.line(to: pt) }
        color.setStroke()
        path.stroke()
    }

    // MARK: Levitate — 3D rotating faceted octahedron over anti-gravity field (Antigravity)

    static func levitate(_ s: SpriteState, in r: NSRect) {
        let ink = NSColor.labelColor
        let col = s.working ? s.accent : ink
        let floatY = s.working ? CGFloat(sin(s.phase * 2 * .pi)) * 1.4 : 0
        let jump = CGFloat(sin(s.hop * .pi)) * 2.4

        let baseRx: CGFloat = 5.4 - floatY * 0.45
        let baseRing = NSBezierPath(ovalIn: NSRect(x: r.midX - baseRx, y: 2.6 - 1.3, width: baseRx * 2, height: 2.6))
        baseRing.lineWidth = 0.95
        col.withAlphaComponent(s.working ? (0.50 - floatY * 0.08) : 0.35).setStroke()
        baseRing.stroke()

        if s.working {
            let p = CGFloat(s.phase)
            let pulseRx = 2.6 + p * 5.2
            let pulseRy = 0.65 + p * 1.15
            let pulse = NSBezierPath(ovalIn: NSRect(x: r.midX - pulseRx, y: 2.6 - pulseRy, width: pulseRx * 2, height: pulseRy * 2))
            pulse.lineWidth = 0.75
            s.accent.withAlphaComponent((1 - p) * 0.42).setStroke()
            pulse.stroke()
        }

        let cy = r.midY + 2.0 + floatY + jump
        let top = NSPoint(x: r.midX, y: cy + 5.2)
        let bottom = NSPoint(x: r.midX, y: cy - 3.9)
        let spin = (s.working ? s.phase : 0.17) * 2 * .pi
        let corners: [(point: NSPoint, angle: Double)] = (0..<4).map { i in
            let a = spin + Double(i) * (.pi / 2)
            return (NSPoint(x: r.midX + 4.8 * CGFloat(sin(a)), y: cy + 0.2 - 0.85 * CGFloat(cos(a))), a)
        }

        for i in 0..<4 {
            let next = (i + 1) % 4
            let a = corners[i].point
            let b = corners[next].point
            let midAngle = corners[i].angle + .pi / 4
            guard cos(midAngle) >= -0.05 else { continue }
            let light = -sin(midAngle)
            let upperColor = light >= 0
                ? Shapes.mix(col, toward: .white, fraction: CGFloat(0.08 + 0.26 * light))
                : Shapes.mix(col, toward: .black, fraction: CGFloat(0.10 - 0.22 * light))
            let lowerColor = light >= 0
                ? Shapes.mix(col, toward: .black, fraction: CGFloat(0.22 - 0.08 * light))
                : Shapes.mix(col, toward: .black, fraction: CGFloat(0.32 - 0.20 * light))
            Shapes.triangle(top, a, b, color: upperColor)
            Shapes.triangle(a, bottom, b, color: lowerColor)
            if cos(midAngle) > 0.55 {
                Shapes.line(top, a, width: 0.55, color: NSColor.white.withAlphaComponent(0.45))
            }
        }
    }

    // MARK: Spark — concave 4-point celestial star with twinkling glints (Gemini)

    static func spark(_ s: SpriteState, in r: NSRect) {
        let col = s.working ? s.accent : NSColor.labelColor
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(s.hop * .pi)) * 2.2)
        let pulse = s.working ? 0.80 + 0.20 * sin(s.phase * 2 * .pi) : 0.88
        let tilt = s.working ? sin(s.phase * 2 * .pi) * 0.14 : 0

        Shapes.curvedStar4(center: c, radius: 7.6 * CGFloat(pulse), pinch: 0.16, angle: tilt, color: col)
        Shapes.curvedStar4(
            center: c,
            radius: 3.2 * CGFloat(pulse),
            pinch: 0.18,
            angle: tilt,
            color: NSColor.white.withAlphaComponent(s.working ? 0.42 : 0.20)
        )

        if s.working {
            let s1 = pow(max(0.0, sin(s.phase * 2 * .pi)), 1.4)
            let s2 = pow(max(0.0, sin((s.phase + 0.5) * 2 * .pi)), 1.4)
            Shapes.curvedStar4(
                center: NSPoint(x: c.x + 5.1, y: c.y + 4.9),
                radius: CGFloat(0.6 + 2.1 * s1),
                pinch: 0.20,
                angle: 0,
                color: s.accent.withAlphaComponent(CGFloat(0.35 + 0.65 * s1))
            )
            Shapes.curvedStar4(
                center: NSPoint(x: c.x - 5.2, y: c.y - 4.7),
                radius: CGFloat(0.5 + 1.8 * s2),
                pinch: 0.20,
                angle: 0,
                color: s.accent.withAlphaComponent(CGFloat(0.30 + 0.70 * s2))
            )
        }
    }

    // MARK: Orbit — moon with tapering comet trail circling a core

    static func orbit(_ s: SpriteState, in r: NSRect) {
        let ink = NSColor.labelColor
        let col = s.working ? s.accent : ink
        let c = NSPoint(x: r.midX, y: r.midY + CGFloat(sin(s.hop * .pi)) * 2.2)
        Shapes.ring(center: c, radius: 6.8, lineWidth: 0.9, color: ink.withAlphaComponent(0.30))
        Shapes.disc(center: c, radius: 2.7, color: ink)
        Shapes.disc(center: NSPoint(x: c.x - 0.6, y: c.y + 0.6), radius: 0.85, color: NSColor.white.withAlphaComponent(0.35))

        let angle = (s.working ? s.phase : 0.125) * 2 * .pi
        if s.working {
            for step in 1...6 {
                let frac = Double(step) / 6.0
                let tailAngle = angle - frac * (72.0 * .pi / 180.0)
                let pt = NSPoint(x: c.x + 6.8 * CGFloat(cos(tailAngle)), y: c.y + 6.8 * CGFloat(sin(tailAngle)))
                let alpha = CGFloat(0.55 - frac * 0.47)
                let radius = CGFloat(1.5 - frac * 1.05)
                Shapes.disc(center: pt, radius: radius, color: col.withAlphaComponent(alpha))
            }
        }
        let moon = NSPoint(x: c.x + 6.8 * CGFloat(cos(angle)), y: c.y + 6.8 * CGFloat(sin(angle)))
        Shapes.disc(center: moon, radius: 2.1, color: col)
        Shapes.disc(center: NSPoint(x: moon.x - 0.45, y: moon.y + 0.45), radius: 0.6, color: NSColor.white.withAlphaComponent(0.45))
    }
}
