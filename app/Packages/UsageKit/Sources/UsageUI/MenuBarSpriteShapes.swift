import AppKit

/// Shared geometric primitives and color blending for vector menu bar sprites.
enum MenuBarSpriteShapes {
    static func mix(_ color: NSColor, toward target: NSColor, fraction: CGFloat) -> NSColor {
        guard let a = color.usingColorSpace(.sRGB), let b = target.usingColorSpace(.sRGB) else {
            return color
        }
        let t = min(max(fraction, 0), 1)
        return NSColor(
            srgbRed: a.redComponent + (b.redComponent - a.redComponent) * t,
            green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
            blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t,
            alpha: a.alphaComponent + (b.alphaComponent - a.alphaComponent) * t
        )
    }

    static func disc(center c: NSPoint, radius r: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)).fill()
    }

    static func ring(center c: NSPoint, radius r: CGFloat, lineWidth: CGFloat, color: NSColor) {
        let path = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        path.lineWidth = lineWidth
        color.setStroke()
        path.stroke()
    }

    static func triangle(_ a: NSPoint, _ b: NSPoint, _ c: NSPoint, color: NSColor) {
        let path = NSBezierPath()
        path.move(to: a)
        path.line(to: b)
        path.line(to: c)
        path.close()
        color.setFill()
        path.fill()
    }

    static func line(_ a: NSPoint, _ b: NSPoint, width: CGFloat, color: NSColor) {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.move(to: a)
        path.line(to: b)
        color.setStroke()
        path.stroke()
    }

    /// Slender tapered diamond ray radiating outward from `center`.
    static func taperedRay(
        center c: NSPoint,
        angle: Double,
        length: CGFloat,
        halfWidth: CGFloat,
        color: NSColor
    ) {
        let ux = CGFloat(cos(angle))
        let uy = CGFloat(sin(angle))
        let nx = -uy
        let ny = ux
        let shoulder = length * 0.28
        let path = NSBezierPath()
        path.move(to: c)
        path.line(to: NSPoint(x: c.x + ux * shoulder + nx * halfWidth, y: c.y + uy * shoulder + ny * halfWidth))
        path.line(to: NSPoint(x: c.x + ux * length, y: c.y + uy * length))
        path.line(to: NSPoint(x: c.x + ux * shoulder - nx * halfWidth, y: c.y + uy * shoulder - ny * halfWidth))
        path.close()
        color.setFill()
        path.fill()
    }

    /// Concave 4-point celestial sparkle star (`✦`) using quadratic-equivalent cubic Beziers.
    static func curvedStar4(
        center c: NSPoint,
        radius: CGFloat,
        pinch: CGFloat,
        angle: Double,
        color: NSColor
    ) {
        let path = NSBezierPath()
        let controlDist = radius * pinch
        for i in 0..<4 {
            let a0 = angle + Double(i) * (.pi / 2)
            let aMid = a0 + .pi / 4
            let a1 = a0 + .pi / 2
            let p0 = NSPoint(x: c.x + radius * CGFloat(cos(a0)), y: c.y + radius * CGFloat(sin(a0)))
            let p1 = NSPoint(x: c.x + radius * CGFloat(cos(a1)), y: c.y + radius * CGFloat(sin(a1)))
            let q = NSPoint(x: c.x + controlDist * CGFloat(cos(aMid)), y: c.y + controlDist * CGFloat(sin(aMid)))
            let cp1 = NSPoint(x: p0.x + (q.x - p0.x) * (2.0 / 3.0), y: p0.y + (q.y - p0.y) * (2.0 / 3.0))
            let cp2 = NSPoint(x: p1.x + (q.x - p1.x) * (2.0 / 3.0), y: p1.y + (q.y - p1.y) * (2.0 / 3.0))
            if i == 0 { path.move(to: p0) }
            path.curve(to: p1, controlPoint1: cp1, controlPoint2: cp2)
        }
        path.close()
        color.setFill()
        path.fill()
    }
}
