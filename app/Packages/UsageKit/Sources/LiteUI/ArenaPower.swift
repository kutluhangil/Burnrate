import Foundation

/// The ultras' light.
extension ArenaPicture {
    /// Colours a dot of a glowing shape by how far out it is.
    private struct Glow {
        let rgb: UInt32
        let time: Double

        func callAsFunction(_ d: Double, _ x: Int, _ y: Int) -> UInt32? {
            d < 0.45 ? ArenaPicture.white : d < 0.72 ? Raster.mix(rgb, 0xFFFFFF, 0.55)
                : (x * 7 + y * 5 + Int(time / 40)) % 7 == 0 ? nil : rgb
        }
    }

    func power(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight) {
        let since = fight.time - u.start, glow = Glow(rgb: fight.color(u.by.team), time: fight.time)
        switch u.skill {
        case .inferno: fireball(&r, u, since, glow)
        case .meteor: rock(&r, u, fight, since)
        case .hyperBeam: beams(&r, u, fight, since, glow)
        case .orbitalStrike: columns(&r, u, fight, since)
        case .blackHole: hole(&r, u, since, glow)
        case .timeStop: break
        }
    }

    /// The flicker comes from the time, so a frame drawn again is the same.
    private func flicker(_ time: Double) -> Double { abs(sin(time * 0.7)) }

    private func fireball(_ r: inout Raster, _ u: Fight.Ultra, _ since: Double, _ glow: Glow) {
        let impact = Fight.impact(u)
        guard since < impact else { return }
        let k = max(0, (since - Fight.charge) / (impact - Fight.charge)), q = k * k
        r.disc(u.heart.x + (u.aim.x - u.heart.x) * q, u.heart.y + (u.aim.y - u.heart.y) * q,
               2 + min(1, since / 1000) * 9 + flicker(glow.time), glow.callAsFunction)
    }

    /// A burning rock out of the sky.
    private func rock(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight, _ since: Double) {
        guard since < Fight.impact(u) else { return }
        let at = fight.meteor(u, since), size = 2 + min(1, since / Fight.charge) * 8
        let (dx, dy) = (u.heart.x - u.aim.x, u.heart.y - u.aim.y), length = max(hypot(dx, dy), 1)
        if since > Fight.charge {
            for k in 0..<22 {
                let far = Double(k) * 1.5, wide = size * (1 - Double(k) / 24)
                r.disc(at.x + dx / length * far, at.y + dy / length * far, max(wide, 1)) { d, x, y in
                    Self.noise(x + k, y - Int(fight.time / 40)) > 0.35 + d * 0.4 ? (k < 7 ? 0xFFD27A : k < 14 ? 0xE88A4A : 0xA8402F) : nil
                }
            }
        }
        r.disc(at.x, at.y, size + 1.5) { d, _, _ in d > 0.8 ? 0xFFD27A : nil }
        r.disc(at.x, at.y, size) { d, x, y in
            Self.noise(x, y) > 0.72 ? 0xF08A4A : d > 0.75 ? 0x9A4A38 : (x * 3 + y * 5) % 7 == 0 ? 0x3A3132 : 0x5C4A46
        }
    }

    private func beams(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight, _ since: Double, _ glow: Glow) {
        let flick = flicker(glow.time), end = Fight.impact(u) + 730
        if since < Fight.charge {
            r.disc(u.heart.x, u.heart.y, 1 + since / 1000 * 5 + flick, glow.callAsFunction)
        } else if u.isClash, since < Fight.clashEnd {
            let other = Glow(rgb: fight.color(u.foe.team), time: fight.time), y = u.heart.y
            let far = u.foe.center.x + u.foe.face * 9, meet = fight.clashPoint(u, since), half = 5 + flick * 1.5
            for (from, light) in [(u.heart.x, glow), (far, other)] {
                for x in Int(min(from, meet))...Int(max(from, meet)) {
                    for dy in -6...6 where abs(Double(dy)) <= half {
                        if let rgb = light(abs(Double(dy)) / half, x, dy) { r.dot(x, Int(y) + dy, rgb) }
                    }
                }
                r.disc(from, y, 7 + flick * 2, light.callAsFunction)
            }
            r.disc(meet, y, 9 + flick * 4) { d, x, y in d < 0.6 || (x * 5 + y * 3 + Int(glow.time / 30)) % 3 == 0 ? Self.white : nil }
        } else if since < end {
            ray(&r, u, since, flick, glow)
            r.disc(u.heart.x, u.heart.y, 8 + flick * 2, glow.callAsFunction)
        }
    }

    /// Whole dots around the beam's line, each painted once.
    private func ray(_ r: inout Raster, _ u: Fight.Ultra, _ since: Double, _ flick: Double, _ glow: Glow) {
        let dx = u.aim.x - u.heart.x, dy = u.aim.y - u.heart.y, length = max(hypot(dx, dy), 1)
        let end = Fight.impact(u) + 730, far = (since - Fight.charge) * 1.2
        let half = (since > end - 250 ? (end - since) / 250 : 1) * (6 + flick * 1.6)
        guard half > 0 else { return }
        for y in 0...Int(Fight.top) {
            for x in 0..<Raster.columns {
                let rx = Double(x) - u.heart.x, ry = Double(y) - u.heart.y, along = (rx * dx + ry * dy) / length
                guard along >= 0, along <= far else { continue }
                let off = abs(rx * dy - ry * dx) / length / half
                if off <= 1, let rgb = glow(off, x, y) { r.dot(x, y, rgb) }
            }
        }
    }

    /// Light from above: thin columns on their way, then a wide one on the foe.
    private func columns(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight, _ since: Double) {
        let rgb = fight.color(u.by.team), hot = Raster.mix(rgb, 0xFFFFFF, 0.55), impact = Fight.impact(u)
        func column(_ x: Double, _ half: Double) {
            guard half > 0 else { return }
            let reach = Int(half.rounded(.up))
            for y in 0..<Int(Fight.top) {
                for dx in -reach...reach {
                    let d = abs(Double(dx)) / half
                    if d <= 1 { r.dot(Int(x) + dx, y, d < 0.4 ? Self.white : d < 0.7 ? hot : rgb) }
                }
            }
        }
        if since < impact {
            // The mark it will hit.
            let turn = fight.time / 160, x = u.foe.center.x, y = u.foe.center.y
            for i in 0..<24 where i % 6 < 4 {
                let a = Double(i) / 24 * 2 * .pi + turn
                r.dot(x + cos(a) * 11, y + sin(a) * 11, 0xFF6A5A)
            }
            for k in [-13.0, -12, 12, 13] { r.dot(x + k, y, 0xFF6A5A); r.dot(x, y + k, 0xFF6A5A) }
        }
        for c in fight.columns(u, since) where c.age < 240 { column(c.x, 3.5 * (1 - c.age / 240)) }
        if since >= impact, since < impact + 520 { column(u.aim.x, 11 * (1 - (since - impact) / 520) + flicker(fight.time)) }
    }

    private func hole(_ r: inout Raster, _ u: Fight.Ultra, _ since: Double, _ glow: Glow) {
        guard since < Fight.impact(u) else { return }
        let radius = 2 + min(1, since / 1500) * 9, hot = Raster.mix(glow.rgb, 0xFFFFFF, 0.55)
        for arm in 0..<4 {
            for k in 0..<34 {
                let a = Double(arm) * 1.57 + Double(k) * 0.13 - glow.time / 130, d = radius + Double(k) * 0.8
                r.dot(u.heart.x + cos(a) * d, u.heart.y + sin(a) * d * 0.72, k < 9 ? Self.white : k < 20 ? hot : glow.rgb)
            }
        }
        r.disc(u.heart.x, u.heart.y, radius) { d, _, _ in d > 0.82 ? 0xB48CF0 : 0x08080C }
    }

    /// The world without colour, the one who stopped it, and the cuts that are felt once it runs again.
    func stopped(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight, caster: (inout Raster) -> Void) {
        let since = fight.time - u.start, impact = Fight.impact(u)
        if since < Fight.charge {
            let k = since / Fight.charge, tick = Int(fight.time / 90)
            for i in 0..<48 where i % 4 != 3 {
                let a = Double(i) / 48 * 2 * .pi
                r.dot(u.heart.x + cos(a) * 9 * k, u.heart.y + sin(a) * 9 * k, i % 12 == 0 ? Self.white : 0xB48CF0)
            }
            let hand = Double(tick) * -0.9
            r.line(u.heart.x, u.heart.y, u.heart.x + cos(hand) * 7 * k, u.heart.y + sin(hand) * 7 * k, Self.white)
            r.line(u.heart.x, u.heart.y, u.heart.x, u.heart.y + 5 * k, Self.gold)
            return
        }
        guard since < impact + 160 else { return }
        r.drain(since < impact ? min(1, (since - Fight.charge) / 90) : 1 - (since - impact) / 160)
        for (i, cut) in u.cuts.enumerated() {
            let isLast = i == u.cuts.count - 1, isOver = since >= impact - 90
            let rgb: UInt32 = isOver || isLast ? Self.white : fight.color(u.by.team)
            r.line(cut.x0, cut.y0, cut.x1, cut.y1, rgb)
            if isOver || isLast { r.line(cut.x0, cut.y0 + 1, cut.x1, cut.y1 + 1, rgb, alpha: 0.7) }
        }
        if since < impact { caster(&r) }
    }
}
