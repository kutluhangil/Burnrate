import Foundation

/// A fighter's own frame: what it does next, how it falls and where it goes between blows.
extension Fight {
    func step(_ b: Fighter, _ dt: Double) {
        let corner = corners[b.team], isAwake = isFighting(b)
        if let g = b.gesture, time > g.until { b.gesture = nil }
        guard !b.isHeld else { return }
        if b.revenge != nil { return stepRevenge(b, dt) }
        if corner.isOut, party == nil {
            b.downUntil = time + 400
            b.move = nil
        }
        if party == nil, let until = b.downUntil, time > until { drop(b) }
        let isReady = isAwake && !b.isDown && party == nil && time > b.stunUntil
        if isReady { act(b, dt) }
        if b.health < 100, !b.isDown { b.health = min(100, b.health + dt * 0.002) }
        fall(b, dt, isReady: isReady)
        b.trail.insert((b.x, b.y), at: 0)
        if b.trail.count > 6 { b.trail.removeLast() }
    }

    /// Goes on with its move, throws the next blow or looks for trouble.
    private func act(_ b: Fighter, _ dt: Double) {
        if raid != nil {
            assail(b, dt)
        } else if let move = b.move {
            if move.kind != .ultra { perform(b, move) }
        } else if time > b.nextBlow, let tokens = takeBlow(b) {
            attack(b, tokens)
        } else {
            wander(b, dt)
        }
    }

    /// What it throws next, if anything is due.
    func takeBlow(_ b: Fighter) -> Int64? {
        let rage = isWild(b) ? 0.5 : 1
        if b.owed > 0 {
            b.nextBlow = time + dice.roll(700, 1500) * rage
            defer { b.owed = 0 }
            return b.owed
        }
        guard isShow else { return nil }
        b.nextBlow = time + dice.roll(1100, 3100) * rage
        let luck = dice.roll()
        return Int64(luck < 0.1 ? dice.roll(8e5, 15e5) : luck < 0.42 ? dice.roll(2.5e5, 6.5e5) : dice.roll(5e4, 2.3e5))
    }

    /// Back into the arena from above.
    private func drop(_ b: Fighter) {
        b.downUntil = nil
        b.health = 100
        b.hasSpentFury = false
        b.x = dice.roll(22, 88)
        b.y = 68
        b.vx = 0
        b.vy = -150
        b.stunUntil = time + 500
        b.isSlammed = true
        b.nextBlow = time + 900
    }

    /// Gravity, rocks, floor and walls.
    private func fall(_ b: Fighter, _ dt: Double, isReady: Bool) {
        let s = dt / 1000
        let isFlying = time < b.floatUntil || (style(b.team) == .pull && isReady)
        if !isFlying { b.vy -= 190 * s }
        let was = b.y
        b.x += b.vx * s
        b.y += b.vy * s
        b.isGrounded = false
        if b.vy <= 0, !isFlying, !b.isSlammed,
           let rock = Self.rocks.first(where: { was >= $0.top - 0.01 && b.y <= $0.top && b.x + 10 > $0.left && b.x + 4 < $0.right }) {
            b.y = rock.top
            b.vy = 0
            b.isGrounded = true
        }
        if b.isThrown { bowl(b) }
        if b.y <= ground { touchDown(b, isReady: isReady) }
        if b.x < 1 || b.x > Self.width - 15 {
            if abs(b.vx) > 70 {
                burst(b.x < 1 ? 1 : Self.width - 1, b.center.y, 9, 0x8E9196, 10)
                jolt(3)
            }
            b.x = min(max(b.x, 1), Self.width - 15)
            b.vx *= -0.5
        }
        // Only whoever drops in is higher: the flags are up there.
        if b.y > Self.ceiling, b.vy > 0 {
            b.y = Self.ceiling
            b.vy = 0
        }
        if b.isGrounded, !isReady || time < b.stunUntil { b.vx *= pow(0.8, dt / 40) }
    }

    /// Sleepers and the fallen float on the lava.
    var ground: Double { max(0, lava - 2) }

    private func touchDown(_ b: Fighter, isReady: Bool) {
        if b.vy < -110 {
            burst(b.center.x, ground, b.isSlammed ? 18 : 9, lava > 1 ? 0xE88A4A : 0x8E9196, b.isSlammed ? 24 : 8)
            jolt(b.isSlammed ? 6 : 2, hold: b.isSlammed ? 60 : 0)
            if b.isSlammed, ground < 1 { scars.append(Scar(x: b.center.x, half: 6, start: time)) }
            b.gesture = (.crouch, time + 130)
        }
        b.isThrown = false
        b.y = ground
        b.vy = time < b.stunUntil && b.vy < -90 ? -b.vy * 0.35 : 0
        b.isSlammed = false
        if lava > 1, isReady {
            // Nobody stands in lava.
            b.vy = 95
            for k in 0..<6 {
                spark(b.center.x, ground + 1, (Double(k) - 2.5) * 16, dice.roll(30, 70),
                      k.isMultiple(of: 2) ? 0xFFD27A : 0xE0705A, 380, 120)
            }
        }
        b.isGrounded = b.vy == 0
    }

    /// Between blows nobody stands still: chase, leap, circle and trade parries that cost nothing.
    private func wander(_ b: Fighter, _ dt: Double) {
        let isFloating = style(b.team) == .pull, pace = isWild(b) ? 1.5 : 1.0
        if b.eye == nil || b.eye?.isGone == true || b.eye?.isDown == true || time > b.thinkAt {
            b.eye = pick(for: b)
            b.thinkAt = time + dice.roll(350, 1050) / pace
            b.side = dice.chance(0.5) ? -1 : 1
            b.gap = dice.roll(10, 32)
            b.high = dice.roll(8, 44)
            if b.isGrounded, !isFloating, dice.chance(0.75) {
                b.vy = dice.roll(75, 122)
                for k in 0..<4 { spark(b.center.x, b.y, (Double(k) - 1.5) * 14, 8, 0x6A6D75, 260) }
            } else if dice.chance(0.3) {
                flourish(b, isFloating: isFloating)
            }
        }
        guard let foe = b.eye else {
            b.vx *= 0.8
            if isFloating { b.vy = (4 + sin(time / 300) * 2 - b.y) * 4 }
            return
        }
        let goal = min(max(foe.x + b.side * b.gap, 8), Self.width - 22), pull = min(1, dt / 90), most = 75 * pace
        b.vx += (min(max((goal - b.x) * 5, -most), most) - b.vx) * pull
        if isFloating { b.vy += (min(max((b.high - b.y) * 4, -60), 60) - b.vy) * pull }
        b.face = foe.x >= b.x ? 1 : -1
        if b.distance(to: foe) < 13, time > b.nextParry, corners[foe.team].isAwake { parry(b, foe) }
    }

    /// A roll, a second jump in the air or a shaken fist: nobody needs it, and it looks alive.
    private func flourish(_ b: Fighter, isFloating: Bool) {
        if b.isGrounded, dice.chance(0.4) {
            b.gesture = (.angry, time + 420)
        } else {
            b.gesture = (.tumble, time + 320)
            b.vx = b.face * 130
            if !b.isGrounded, !isFloating { b.vy = max(b.vy, 85) }
        }
    }

    /// Whether it moves faster and hits more often.
    func isWild(_ b: Fighter) -> Bool { corners[b.team].isRaging || time < b.furyUntil }

    /// Whom it goes for: mostly the nearest, and rather someone awake.
    func pick(for b: Fighter) -> Fighter? {
        let all = foes(of: b), awake = all.filter { corners[$0.team].isAwake }
        let pool = (!awake.isEmpty && dice.chance(0.8) ? awake : all).sorted { $0.distance(to: b) < $1.distance(to: b) }
        return dice.chance(0.6) ? pool.first : pool.randomElement(using: &dice)
    }
}
