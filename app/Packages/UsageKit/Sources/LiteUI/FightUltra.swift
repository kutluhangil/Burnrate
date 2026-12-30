import Foundation

/// A tool's greatest blows, two for each style.
enum Skill: CaseIterable {
    case inferno, meteor, hyperBeam, orbitalStrike, blackHole, timeStop

    static func of(_ style: FightStyle) -> [Skill] {
        switch style {
        case .fire: [.inferno, .meteor]
        case .beam: [.hyperBeam, .orbitalStrike]
        case .pull: [.blackHole, .timeStop]
        }
    }
}

/// The ultras: a second of charging that darkens the arena, then the blow.
extension Fight {
    static let charge = 1000.0
    /// Two beams that meet push this long before one gives way.
    static let clashEnd = 2100.0
    private static let columns = 6
    private static let cuts = 9

    /// How dark the arena is around a charging ultra, 0…1.
    var dimming: Double {
        guard let u = ultra else { return 0 }
        let since = time - u.start, end = Self.end(u)
        return min(1, since / 500) * (since > end - 400 ? max(0, (end - since) / 400) : 1)
    }

    /// When the blow lands.
    static func impact(_ u: Ultra) -> Double {
        switch u.skill {
        case .inferno: 1420
        case .meteor: 1560
        case .hyperBeam: u.isClash ? clashEnd : 1120
        case .orbitalStrike: 1780
        case .blackHole: 1900
        case .timeStop: 2080
        }
    }

    static func end(_ u: Ultra) -> Double { max(2300, impact(u) + 750) }

    func unleash(_ b: Fighter, _ foe: Fighter, _ tokens: Int64) {
        let skill = Skill.of(style(b.team)).randomElement(using: &dice) ?? .inferno
        // A foe with strength of its own answers a beam with a beam.
        let isClash = skill == .hyperBeam && energy[foe.team] >= 0.35 && corners[foe.team].isAwake
        if isClash {
            letGo(foe)
            energy[foe.team] = 0
        }
        energy[b.team] = 0
        b.move = Fighter.Move(.ultra, at: foe, tokens: tokens, start: time)
        ultra = Ultra(skill: skill, isClash: isClash, by: b, foe: foe, tokens: tokens, start: time, aim: foe.center,
                      heart: (b.center.x, b.y + 18))
        lastUltra = time
        cry = Cry(shout: isClash ? .clash : .ultra(skill), team: b.team, start: clock)
    }

    func stepUltra() {
        guard var u = ultra else { return }
        let b = u.by, since = time - u.start, impact = Self.impact(u)
        guard !b.isGone, !b.isDown else {
            ultra = nil
            return
        }
        pose(u, since)
        u.heart = heart(of: u)
        if since < Self.charge {
            u.aim = u.foe.center
            gather(at: u.heart, color(b.team))
            rally(u)
            shake = max(shake, since / 700)
        } else {
            if since < impact { build(&u, since) }
            if since > impact, !u.hasHit { hit(&u) }
            if u.skill == .hyperBeam, u.hasHit, since < impact + 680 { push(u, since - impact) }
        }
        ultra = u
        if since > Self.end(u) {
            b.move = nil
            b.nextBlow = time + 900
            ultra = nil
        }
    }

    private func heart(of u: Ultra) -> (x: Double, y: Double) {
        let b = u.by
        return switch u.skill {
        case .inferno, .orbitalStrike, .timeStop: (b.center.x, b.y + 21)
        // The rock comes from the far corner of the sky.
        case .meteor: (u.foe.x > Self.width / 2 ? 18 : 104, 66)
        case .hyperBeam: (b.center.x + b.face * 9, b.y + 7)
        case .blackHole: (Self.width / 2, 26)
        }
    }

    // MARK: Charging

    /// Where it throws from: over its foe, from the far side, or above the middle.
    private func pose(_ u: Ultra, _ since: Double) {
        let b = u.by, isRight = u.foe.x > Self.width / 2, far = isRight ? 14.0 : Self.width - 28
        let spot: (x: Double, y: Double) = switch u.skill {
        case .inferno: (min(max(u.foe.x + (isRight ? -42 : 42), 18), 90), 27)
        case .meteor, .orbitalStrike: (far, 20)
        case .hyperBeam: (far, 21)
        case .blackHole: (Self.width / 2 - 7, 48)
        case .timeStop: (Self.width / 2 - 7, 30)
        }
        (b.stunUntil, b.hurtAt, b.floatUntil) = (0, -1e9, time + 100)
        b.gesture = (since < Self.charge || u.skill == .orbitalStrike || u.skill == .blackHole ? .cast : .hurl, time + 60)
        if since < Self.charge { b.face = u.foe.x >= b.x ? 1 : -1 }
        if u.isClash, since < Self.clashEnd { brace(u.foe, x: isRight ? Self.width - 28 : 14, facing: -b.face, since) }
        // In the stopped moment it is wherever its last cut ended.
        guard u.skill != .timeStop || since < Self.charge || u.hasHit else { return }
        b.vx = (spot.x - b.x) * 7
        b.vy = (spot.y - b.y) * 7
    }

    /// The other end of two beams.
    private func brace(_ foe: Fighter, x: Double, facing: Double, _ since: Double) {
        (foe.stunUntil, foe.floatUntil, foe.hurtAt) = (time + 100, time + 100, -1e9)
        foe.gesture = (since < Self.charge ? .cast : .hurl, time + 60)
        foe.vx = (x - foe.x) * 7
        foe.vy = (21 - foe.y) * 7
        foe.face = facing
        if since < Self.charge { gather(at: (foe.center.x + facing * 9, foe.y + 7), color(foe.team), count: 2) }
    }

    private func gather(at heart: (x: Double, y: Double), _ rgb: UInt32, count: Int = 4) {
        for i in 0..<count {
            let a = dice.roll(0, 2 * .pi), r = dice.roll(18, 32)
            let dx = cos(a) * r, dy = sin(a) * r
            spark(heart.x + dx, heart.y + dy, -dx * 3.2, -dy * 3.2, i.isMultiple(of: 3) ? 0xFFF3D0 : rgb, 290)
        }
    }

    /// The sub-agents lend their strength.
    private func rally(_ u: Ultra) {
        for mate in fighters where mate.team == u.by.team && mate !== u.by && !mate.isDown && !mate.isHeld {
            letGo(mate)
            mate.gesture = (.cast, time + 100)
            mate.vx *= 0.8
            let (dx, dy) = (u.heart.x - mate.center.x, u.heart.y - mate.center.y - 8)
            spark(mate.center.x, mate.center.y + 8, dx * 2.4, dy * 2.4, color(u.by.team), 400)
        }
    }

    // MARK: Between the charge and the blow

    private func build(_ u: inout Ultra, _ since: Double) {
        switch u.skill {
        case .blackHole: swallow(u.by)
        case .orbitalStrike: march(&u, since)
        case .timeStop: cut(&u, since)
        case .hyperBeam where u.isClash:
            shake = max(shake, 4)
            let x = clashPoint(u, since)
            for _ in 0..<4 { spark(x, u.heart.y, dice.roll(-70, 70), dice.roll(-90, 90), dice.chance(0.5) ? 0xFFFBEF : 0xDCB364, 260) }
        case .meteor:
            let at = meteor(u, since)
            for _ in 0..<4 { spark(at.x + dice.roll(-7, 7), at.y + dice.roll(0, 9), 0, 30, dice.chance(0.3) ? 0xFFD27A : 0xE0705A, 420) }
            shake = max(shake, 3)
        case .inferno, .hyperBeam: break
        }
    }

    /// Where the two beams meet: it sways, then goes to the loser.
    func clashPoint(_ u: Ultra, _ since: Double) -> Double {
        let far = u.foe.center.x + u.foe.face * 9, sway = 0.5 + 0.17 * sin((since - Self.charge) / 95)
        let last = max(0, (since - Self.clashEnd + 250) / 250)
        return u.heart.x + (far - u.heart.x) * (sway + (1 - sway) * min(1, last))
    }

    func meteor(_ u: Ultra, _ since: Double) -> (x: Double, y: Double) {
        let k = max(0, (since - Self.charge) / (Self.impact(u) - Self.charge)), q = k * k
        return (u.heart.x + (u.aim.x - u.heart.x) * q, u.heart.y + (u.aim.y - u.heart.y) * q)
    }

    /// Where the columns of light have struck so far, with the time since each.
    func columns(_ u: Ultra, _ since: Double) -> [(x: Double, age: Double)] {
        let from = u.by.center.x < Self.width / 2 ? 26.0 : 96
        return (0..<Self.columns).compactMap { i in
            let age = since - Self.charge - Double(i) * 125
            return age >= 0 ? (from + (u.aim.x - from) * Double(i) / Double(Self.columns), age) : nil
        }
    }

    /// Columns of light walk towards the foe.
    private func march(_ u: inout Ultra, _ since: Double) {
        let struck = columns(u, since)
        guard struck.count > u.count, let x = struck.last?.x else { return }
        u.count = struck.count
        burst(x, 1, 10, color(u.by.team), 12)
        scars.append(Scar(x: x, half: 3, start: time))
        jolt(4, hold: 20)
        for foe in foes(of: u.by) where abs(foe.center.x - x) < 11 && foe !== u.foe {
            (foe.vx, foe.vy, foe.hurtAt, foe.stunUntil) = (dice.roll(-60, 60), 100, time, time + 400)
        }
    }

    /// The moment stands still for everyone else, and it cuts through them again and again.
    private func cut(_ u: inout Ultra, _ since: Double) {
        let b = u.by, foes = foes(of: b)
        for foe in foes {
            letGo(foe)
            (foe.vx, foe.vy, foe.floatUntil, foe.stunUntil) = (0, 0, time + 100, time + 200)
        }
        (b.vx, b.vy) = (0, 0)
        guard since > Self.charge + 120 + Double(u.cuts.count) * 90, u.cuts.count < Self.cuts else { return }
        let foe = u.cuts.count.isMultiple(of: 2) ? u.foe : foes.randomElement(using: &dice) ?? u.foe
        let a = dice.roll(-0.9, 0.9), way = u.cuts.count.isMultiple(of: 2) ? 1.0 : -1, reach = 17.0
        let from = (x: foe.center.x - cos(a) * reach * way, y: foe.center.y - sin(a) * reach)
        let to = (x: foe.center.x + cos(a) * reach * way, y: foe.center.y + sin(a) * reach)
        u.cuts.append(Cut(x0: from.x, y0: from.y, x1: to.x, y1: to.y))
        b.face = way
        b.x = min(max(to.x - 7, 1), Self.width - 15)
        b.y = min(max(to.y - 6, ground), Self.ceiling)
        jolt(1.5)
    }

    /// Everyone falls towards the hole.
    private func swallow(_ b: Fighter) {
        for foe in foes(of: b) where !foe.isHeld {
            let dx = Self.width / 2 - 7 - foe.x, dy = 20 - foe.y
            letGo(foe)
            foe.gesture = (.tumble, time + 100)
            (foe.stunUntil, foe.floatUntil) = (time + 200, time + 100)
            foe.vx = dx * 4 + dy * 5
            foe.vy = dy * 4 - dx * 5
        }
    }

    // MARK: The blow

    private func hit(_ u: inout Ultra) {
        let b = u.by, rgb = color(b.team)
        u.hasHit = true
        if u.skill == .blackHole { u.aim = u.heart }
        if u.isClash || u.skill == .timeStop { u.aim = u.foe.center }
        jolt(10, hold: 110)
        flashAt = clock
        slowUntil = clock + 500
        for foe in foes(of: b) {
            let way = foe === u.foe && u.skill == .hyperBeam ? b.face : foe.center.x >= u.aim.x ? 1 : -1
            strike(b, foe, foe === u.foe ? u.tokens : 0, way, power: 2)
        }
        burst(u.aim.x, u.aim.y, 34, rgb, 60)
        burst(u.aim.x, u.aim.y, 20, 0xFFF3D0, 20)
        stars.append(Star(x: u.aim.x, y: u.aim.y, size: 18, start: time))
        if u.skill == .inferno { pillar = Pillar(x: u.aim.x, start: time) }
        if u.skill != .timeStop, u.aim.y < 30 { scars.append(Scar(x: u.aim.x, half: u.skill == .meteor ? 14 : 10, start: time)) }
        for i in 0..<26 {
            spark(dice.roll(0, Self.width), 1, dice.roll(-20, 20), dice.roll(50, 140), i.isMultiple(of: 2) ? 0x4A4D55 : 0x6A6D75, 700, 150)
        }
    }

    /// The beam carries its target to the wall.
    private func push(_ u: Ultra, _ since: Double) {
        let foe = u.foe, dx = u.aim.x - u.heart.x, dy = u.aim.y - u.heart.y, length = max(hypot(dx, dy), 1)
        let run = length + since * 0.09
        shake = max(shake, 4)
        foe.x = min(max(u.heart.x + dx / length * run - 7, 1), Self.width - 15)
        foe.y = min(max(0, u.heart.y + dy / length * run - 6), Self.ceiling)
        (foe.vx, foe.vy, foe.floatUntil) = (u.by.face * 90, 30, time + 60)
        if !foe.isDown { (foe.stunUntil, foe.hurtAt) = (time + 300, time) }
    }
}
