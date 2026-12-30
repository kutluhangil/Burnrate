import Foundation

/// What makes a hit felt: arcs, stars, lightning, broken glass and a floor that remembers.
extension ArenaPicture {
    /// The way of a fist or a foot, bright at its end.
    func arc(_ r: inout Raster, _ s: Fight.Smear, _ time: Double) {
        let k = (time - s.start) / 130, alpha = 0.9 * (1 - k)
        guard alpha > 0 else { return }
        /// From an angle to another around the shoulder, at a distance.
        func sweep(_ from: Double, _ to: Double, _ radius: Double) {
            for i in 0..<16 {
                let p = Double(i) / 15, a = from + (to - from) * p
                for thick in 0..<2 {
                    r.dot(s.x + cos(a) * (radius - Double(thick)) * s.face, s.y + sin(a) * (radius - Double(thick)),
                          p > 0.6 ? Self.white : 0xFFE9A8, alpha: alpha * (0.25 + 0.75 * p))
                }
            }
        }
        switch s.act {
        case .uppercut: sweep(-0.7, 1.4, 13)
        case .smash: sweep(1.5, -0.7, 14)
        case .kick: sweep(-1.1, 0.35, 15)
        default:
            for i in 0..<9 { r.dot(s.x + s.face * Double(5 + i), s.y, i > 5 ? Self.white : 0xFFE9A8, alpha: alpha * Double(i + 3) / 11) }
        }
    }

    /// Eight points that shoot out and vanish.
    func star(_ r: inout Raster, _ s: Fight.Star, _ time: Double) {
        let k = (time - s.start) / 150
        guard k >= 0, k < 1 else { return }
        for i in 0..<8 {
            let a = Double(i) / 8 * 2 * .pi, far = s.size * (i.isMultiple(of: 2) ? 1 : 0.6) * (0.5 + 0.5 * k), near = s.size * k * 0.8
            r.line(s.x + cos(a) * near, s.y + sin(a) * near, s.x + cos(a) * far, s.y + sin(a) * far,
                   i.isMultiple(of: 2) ? Self.white : 0xFFD27A)
        }
        if k < 0.4 { r.disc(s.x, s.y, s.size * 0.3) { _, _, _ in Self.white } }
    }

    func bolt(_ r: inout Raster, _ b: Fight.Bolt, _ clock: Double) {
        let age = clock - b.start
        guard age < 260 else { return }
        // It strikes, dims and strikes again.
        let alpha = age < 90 ? 1 : age < 130 ? 0.35 : 1 - (age - 130) / 130
        var x = b.x + Double((b.seed % 9) - 4), y = Fight.top
        while y > b.y {
            let next = max(b.y, y - 6), p = (y - b.y) / Fight.top
            let to = next == b.y ? b.x : b.x + (Self.noise(b.seed, Int(next)) - 0.5) * 18 * p
            r.line(x, y, to, next, Self.white, alpha: alpha)
            r.line(x + 1, y, to + 1, next, 0x9FD4F0, alpha: alpha)
            if Self.noise(Int(next), b.seed) > 0.66 { r.line(to, next, to + (to > b.x ? 8 : -8), next - 5, 0x9FD4F0, alpha: alpha * 0.8) }
            (x, y) = (to, next)
        }
    }

    /// Cracks in the glass in front of everything.
    func crack(_ r: inout Raster, _ c: Fight.Crack, _ clock: Double) {
        let age = clock - c.start, alpha = 0.85 * min(1, (Fight.glassLength - age) / 700)
        guard alpha > 0 else { return }
        let rays = 11, reach = 26 * min(1, age / 90), seed = Int(c.x) * 31 + Int(c.y)
        func corner(_ i: Int, _ ring: Int) -> (x: Double, y: Double) {
            let a = (Double(i % rays) + (Self.noise(seed + i % rays, 1) - 0.5) * 0.7) / Double(rays) * 2 * .pi
            let bend = (Self.noise(seed + i % rays, ring + 7) - 0.5) * 0.35
            let far = min(reach, Double(ring) * (6 + Self.noise(seed + i % rays, 3) * 4))
            return (c.x + cos(a + bend) * far, c.y + sin(a + bend) * far)
        }
        for i in 0..<rays {
            for ring in 0..<3 where ring < 2 || i.isMultiple(of: 2) {
                let (from, to) = (corner(i, ring), corner(i, ring + 1))
                r.line(from.x, from.y, to.x, to.y, 0xE8F2F6, alpha: alpha * (ring == 2 ? 0.6 : 1))
            }
            if i % 3 != 2 {
                let (from, to) = (corner(i, 1), corner(i + 1, 1))
                r.line(from.x, from.y, to.x, to.y, 0xB8CCD4, alpha: alpha * 0.7)
            }
        }
        r.disc(c.x, c.y, 2) { _, _, _ in Self.white }
    }

    /// Burnt floor that cools down.
    func scars(_ r: inout Raster, _ fight: Fight) {
        for s in fight.scars {
            let k = (fight.time - s.start) / Fight.scarLength, heat = max(0, 1 - k * 2.5), alpha = min(1, (1 - k) * 4)
            for dx in Int(-s.half)...Int(s.half) {
                let depth = 1 + Int((1 - abs(Double(dx)) / (s.half + 1)) * 3)
                for d in 1...depth {
                    let isGlowing = Self.noise(dx + Int(s.x), d + Int(fight.time / 260)) < heat * 0.6
                    r.dot(Int(s.x) + dx, -d, isGlowing ? 0xF08A4A : 0x18171A, alpha: alpha)
                }
            }
        }
    }

    /// Each tool's store for its next ultra, along the bottom edge; full, it blinks.
    func stores(_ r: inout Raster, _ fight: Fight, _ tick: Int) {
        let length = 24, slot = Fight.width / Double(max(fight.corners.count, 1))
        for (team, energy) in fight.energy.enumerated() {
            let left = Int((Double(team) + 0.5) * slot) - length / 2, lit = Int(energy * Double(length)), rgb = fight.color(team)
            for dx in -1...length { for y in -4 ... -2 { r.dot(left + dx, y, 0x111114) } }
            for dx in 0..<length {
                r.dot(left + dx, -3, dx >= lit ? 0x3A3B40 : energy >= 1 && tick % 4 < 2 ? Self.white : rgb)
            }
        }
    }
}
