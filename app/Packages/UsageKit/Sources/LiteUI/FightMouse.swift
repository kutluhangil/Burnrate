import Foundation

/// The mouse in the arena: a click hits, a drag picks up and throws. It costs nobody health and
/// makes no points; those are for tokens alone.
extension Fight {
    /// Clicks in a row before a fighter has had enough.
    static let patience = 5
    private static let reach = 11.0

    func fighter(at x: Double, _ y: Double) -> Fighter? {
        fighters.filter { hypot($0.center.x - x, $0.center.y - y) < Self.reach }
            .min { hypot($0.center.x - x, $0.center.y - y) < hypot($1.center.x - x, $1.center.y - y) }
    }

    /// A click: on a fighter a hit, on the sun or moon falling stars, anywhere else a bolt of lightning.
    func poke(_ x: Double, _ y: Double) {
        guard clock - pokedAt > 60 else { return }
        pokedAt = clock
        if party != nil {
            burst(x, y, 13, [0xDCB364, 0xF2EEE6, 0xE88A4A].randomElement(using: &dice) ?? 0xDCB364, 24)
        } else if let b = fighter(at: x, y) {
            hit(b, x, y)
        } else if hypot(x - ArenaPlace.light.x, y - ArenaPlace.light.y) < ArenaPlace.light.radius {
            fallingStars()
        } else {
            lightning(x, y)
        }
    }

    private func hit(_ b: Fighter, _ x: Double, _ y: Double) {
        let way = b.center.x >= x ? 1.0 : -1
        stars.append(Star(x: x, y: y, size: 7, start: time))
        jolt(2, hold: 45)
        for _ in 0..<8 { spark(x, y, dice.roll(-30, 80) * way, dice.roll(-20, 80), dice.chance(0.5) ? 0xFFF3D0 : 0xDCB364, 300, 90) }
        // Nothing stops an ultra, and whoever waits for its limit only twitches.
        guard ultra?.by !== b, !b.isDown, b.revenge == nil else {
            b.hurtAt = time
            return
        }
        letGo(b)
        b.wokenUntil = time + 5000
        (b.hurtAt, b.stunUntil, b.floatUntil) = (time, time + 380, 0)
        b.vx = way * dice.roll(60, 95)
        // From below it goes up, so quick clicks keep it in the air.
        b.vy = y < b.center.y ? 105 : 70
        b.isGrounded = false
        b.pokes = clock - b.pokedAt < 1100 ? b.pokes + 1 : 1
        b.pokedAt = clock
        guard b.pokes >= Self.patience else { return }
        b.pokes = 0
        b.revenge = Fighter.Revenge(start: time, x: min(max(x - 7, 1), Self.width - 15), y: min(max(y - 6, 4), Self.ceiling))
        b.gesture = (.angry, time + 450)
    }

    /// It drops what it was doing; tokens it was about to throw wait for the next blow.
    func letGo(_ b: Fighter) {
        if let move = b.move, move.kind != .ultra, !move.hasShot { b.owed += move.tokens }
        b.owed += b.assault?.tokens ?? 0
        b.move = nil
        b.assault = nil
        b.gesture = nil
    }

    /// It shakes its fist, leaps to where the click was and punches the glass.
    func stepRevenge(_ b: Fighter, _ dt: Double) {
        guard let r = b.revenge else { return }
        let since = time - r.start
        b.trail.insert((b.x, b.y), at: 0)
        if b.trail.count > 6 { b.trail.removeLast() }
        b.face = r.x >= b.x ? 1 : -1
        if since < 450 {
            b.y = max(ground, b.y - 0.12 * dt)
            return
        }
        guard since > 700 else {
            b.gesture = (.windUp, time + 60)
            let pull = min(1, dt / 70)
            b.x += (r.x - b.x) * pull
            b.y += (r.y - b.y) * pull
            return
        }
        b.revenge = nil
        (b.vx, b.vy, b.isGrounded) = (-b.face * 40, 40, false)
        (b.stunUntil, b.wokenUntil) = (time + 500, time + 3000)
        b.gesture = (.cross, time + 200)
        glass = Crack(x: b.center.x + b.face * 8, y: b.center.y, start: clock)
        stars.append(Star(x: b.center.x + b.face * 8, y: b.center.y, size: 13, start: time))
        jolt(9, hold: 90)
    }

    private func lightning(_ x: Double, _ y: Double) {
        let under = Self.rocks.first { x >= $0.left && x <= $0.right && y > $0.top - 3 }?.top ?? ground
        bolts.append(Bolt(x: x, y: under, seed: Int(clock), start: clock))
        burst(x, under, 9, 0x9FD4F0, 14)
        jolt(4, hold: 30)
        for b in fighters where !b.isDown && b.revenge == nil && ultra?.by !== b && abs(b.center.x - x) < 15 && b.y > under - 4 {
            letGo(b)
            (b.hurtAt, b.stunUntil, b.wokenUntil, b.floatUntil) = (time, time + 450, time + 5000, 0)
            (b.vx, b.vy, b.isGrounded) = (b.center.x >= x ? 70 : -70, 100, false)
        }
    }

    private func fallingStars() {
        for _ in 0..<26 {
            spark(ArenaPlace.light.x + dice.roll(-40, 20), ArenaPlace.light.y + dice.roll(0, 18), dice.roll(-90, -40), dice.roll(-40, -10),
                  dice.chance(0.4) ? 0xFFF3D0 : 0xDCB364, dice.roll(700, 1400), 30)
        }
        flashAt = clock - 130
    }

    // MARK: Picking up

    /// Takes the fighter under the mouse; false if there is none to take.
    func grab(_ x: Double, _ y: Double) -> Bool {
        guard party == nil, let b = fighter(at: x, y), !b.isDown, b.revenge == nil, ultra?.by !== b, ultra?.foe !== b else { return false }
        letGo(b)
        b.isHeld = true
        return true
    }

    func carry(to x: Double, _ y: Double) {
        guard let b = fighters.first(where: \.isHeld) else { return }
        (b.vx, b.vy) = (0, 0)
        b.x = min(max(x - 7, 1), Self.width - 15)
        b.y = min(max(y - 8, ground), Self.ceiling)
        b.trail = []
        b.gesture = (.dangle, time + 200)
    }

    /// Lets go with the mouse's speed, in dots a second.
    func release(_ vx: Double, _ vy: Double) {
        guard let b = fighters.first(where: \.isHeld) else { return }
        b.isHeld = false
        (b.vx, b.vy) = (min(max(vx, -260), 260), min(max(vy, -260), 200))
        (b.isGrounded, b.isThrown, b.floatUntil) = (false, hypot(b.vx, b.vy) > 60, 0)
        (b.stunUntil, b.wokenUntil) = (time + 700, time + 5000)
        b.gesture = nil
    }

    /// A thrown fighter knocks over whoever it meets.
    func bowl(_ b: Fighter) {
        let others = fighters.filter { $0 !== b && !$0.isDown && !$0.isHeld && $0.revenge == nil && ultra?.by !== $0 }
        for foe in others where foe.distance(to: b) < 11 {
            letGo(foe)
            let way = b.vx >= 0 ? 1.0 : -1
            (foe.hurtAt, foe.stunUntil, foe.wokenUntil, foe.floatUntil) = (time, time + 500, time + 5000, 0)
            (foe.vx, foe.vy, foe.isGrounded) = (way * 90, 80, false)
            b.vx *= -0.4
            b.isThrown = false
            stars.append(Star(x: (b.center.x + foe.center.x) / 2, y: (b.center.y + foe.center.y) / 2, size: 9, start: time))
            jolt(4, hold: 60)
            return
        }
    }
}
