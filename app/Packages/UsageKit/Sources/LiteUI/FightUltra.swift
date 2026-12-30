import Foundation

/// The ultras: a second of charging that darkens the arena, then the tool's greatest blow.
extension Fight {
    static let charge = 1000.0
    static let ultraEnd = 2300.0

    /// How dark the arena is around a charging ultra, 0…1.
    var dimming: Double {
        guard let u = ultra else { return 0 }
        let since = time - u.start
        return min(1, since / 500) * (since > 1900 ? max(0, (Self.ultraEnd - since) / 400) : 1)
    }

    /// When the blow lands.
    static func impact(_ style: FightStyle) -> Double {
        switch style {
        case .fire: 1420
        case .beam: 1120
        case .pull: 1900
        }
    }

    func stepUltra() {
        guard var u = ultra else { return }
        let b = u.by, style = style(b.team), since = time - u.start
        guard !b.isGone, !b.isDown else {
            ultra = nil
            return
        }
        pose(b, u, style, since)
        u.heart = switch style {
        case .fire: (b.center.x, b.y + 21)
        case .beam: (b.center.x + b.face * 9, b.y + 7)
        case .pull: (Self.width / 2, 26)
        }
        if since < Self.charge {
            u.aim = u.foe.center
            gather(at: u.heart, color(b.team))
            shake = max(shake, since / 700)
        } else {
            if style == .pull, since < Self.impact(style) { swallow(b) }
            if since > Self.impact(style), !u.hasHit { hit(&u, style) }
            if style == .beam, u.hasHit, since < 1800 { push(u, since) }
        }
        ultra = u
        if since > Self.ultraEnd {
            b.move = nil
            b.nextBlow = time + 900
            ultra = nil
        }
    }

    /// Where it throws from: over its foe, from the far side, or above the middle.
    private func pose(_ b: Fighter, _ u: Ultra, _ style: FightStyle, _ since: Double) {
        let isRight = u.foe.x > Self.width / 2
        let spot: (x: Double, y: Double) = switch style {
        case .fire: (min(max(u.foe.x + (isRight ? -42 : 42), 18), 90), 27)
        case .beam: (isRight ? 14 : Self.width - 28, 21)
        case .pull: (Self.width / 2 - 7, 48)
        }
        (b.stunUntil, b.hurtAt, b.floatUntil) = (0, -1e9, time + 100)
        b.vx = (spot.x - b.x) * 7
        b.vy = (spot.y - b.y) * 7
        if since < Self.charge { b.face = u.foe.x >= b.x ? 1 : -1 }
    }

    private func gather(at heart: (x: Double, y: Double), _ rgb: UInt32) {
        for i in 0..<4 {
            let a = dice.roll(0, 2 * .pi), r = dice.roll(18, 32)
            let dx = cos(a) * r, dy = sin(a) * r
            spark(heart.x + dx, heart.y + dy, -dx * 3.2, -dy * 3.2, i.isMultiple(of: 3) ? 0xFFF3D0 : rgb, 290)
        }
    }

    /// Everyone falls towards the hole.
    private func swallow(_ b: Fighter) {
        for foe in foes(of: b) {
            let dx = Self.width / 2 - 7 - foe.x, dy = 20 - foe.y
            (foe.stunUntil, foe.floatUntil, foe.move) = (time + 200, time + 100, nil)
            foe.vx = dx * 4 + dy * 5
            foe.vy = dy * 4 - dx * 5
        }
    }

    private func hit(_ u: inout Ultra, _ style: FightStyle) {
        let b = u.by, rgb = color(b.team)
        u.hasHit = true
        if style == .pull { u.aim = u.heart }
        jolt(10, hold: 110)
        flashAt = clock
        for foe in foes(of: b) {
            let way = foe === u.foe && style == .beam ? b.face : foe.center.x >= u.aim.x ? 1 : -1
            strike(b, foe, foe === u.foe ? u.tokens : 0, way, power: 2)
        }
        burst(u.aim.x, u.aim.y, 34, rgb, 60)
        burst(u.aim.x, u.aim.y, 20, 0xFFF3D0, 20)
        if style == .fire { pillar = Pillar(x: u.aim.x, start: time) }
        for i in 0..<26 {
            spark(dice.roll(0, Self.width), 1, dice.roll(-20, 20), dice.roll(50, 140), i.isMultiple(of: 2) ? 0x4A4D55 : 0x6A6D75, 700, 150)
        }
    }

    /// The beam carries its target to the wall.
    private func push(_ u: Ultra, _ since: Double) {
        let foe = u.foe, dx = u.aim.x - u.heart.x, dy = u.aim.y - u.heart.y, length = max(hypot(dx, dy), 1)
        let run = length + (since - Self.impact(.beam)) * 0.09
        shake = max(shake, 4)
        foe.x = min(max(u.heart.x + dx / length * run - 7, 1), Self.width - 15)
        foe.y = max(0, u.heart.y + dy / length * run - 6)
        (foe.vx, foe.vy, foe.floatUntil) = (u.by.face * 90, 30, time + 60)
        if !foe.isDown { (foe.stunUntil, foe.hurtAt) = (time + 300, time) }
    }
}
