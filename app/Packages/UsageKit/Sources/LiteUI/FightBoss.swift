import Foundation

/// The week's boss. It stands behind the fight; now and then the tools leave one another alone and go
/// for it together. Its health is the week's tokens and nothing else: the hits here only show them.
extension Fight {
    /// One of those attacks; times are the fight's.
    struct Raid {
        let start: Double
        /// When everyone lines up for the blow they strike together.
        var gather: Double
        /// The boss does not survive it.
        var isLast: Bool
        var blow: BossBlow?
        var nextBlow: Double
        private(set) var hurtAt = -1e9
        /// When its body last lit up. Blows land many times a second, its light may not: flashes that
        /// fast over so much of the screen can harm people with photosensitive epilepsy.
        private(set) var litAt = -1e9
        var hasLanded = false

        mutating func hurt(at time: Double) {
            hurtAt = time
            if time - litAt >= 450 { litAt = time }
        }
    }

    /// The boss hits back: a stamp that throws everyone off the floor, or a look that burns.
    struct BossBlow {
        let isStamp: Bool
        let start: Double
        /// The way its look sweeps.
        let way: Double
        var hasLanded = false
    }

    /// A fighter on its way to the boss and at it.
    struct Assault {
        let x, y: Double
        let start: Double
        let tokens: Int64
        let script: [Act]
        var count = 0
        var nextHit: Double?
    }

    static let bossX = 61.0
    static let bossEye = 43.0
    static let bossHeart = 39.0
    static let raidEntry = 1000.0
    private static let raidLength = 11_500.0
    private static let lastLength = 4500.0
    private static let raidRest = 80_000.0
    /// From lining up to the beams, and to where they break through.
    static let raidCharge = 900.0
    static let raidImpact = 2000.0
    static let bossRetreat = 900.0
    static let bossFall = 2800.0
    static let stampAt = 520.0
    static let gazeAt = 450.0
    static let gazeEnd = 1350.0

    var isBossUp: Bool { boss.map { !$0.isBeaten || raid != nil || isBossDue } ?? false }

    /// The tool has work, or was woken to see the boss fall.
    func isFighting(_ b: Fighter) -> Bool {
        corners[b.team].isAwake || b.owed > 0 || (raid?.isLast == true && time < b.wokenUntil)
    }

    private var raiders: [Fighter] { fighters.filter { !$0.isDown && !$0.isHeld && $0.revenge == nil && isFighting($0) } }

    // MARK: Its course

    /// The week's goal is reached: the next raid is the boss's last.
    func slay() {
        guard boss != nil else { return }
        guard var r = raid, time < r.gather else {
            isBossDue = true
            return
        }
        r.isLast = true
        r.gather = min(r.gather, time + 1500)
        raid = r
        wake()
    }

    func stepRaid(_ dt: Double) {
        if let boss { bossHealth += min(max(boss.health - bossHealth, -dt * 0.0003), dt * 0.0003) }
        guard let r = raid else { return startRaid() }
        let since = time - r.gather
        if since < 0 { return stepBossBlow() }
        raid?.blow = nil
        if since < Self.raidImpact { return charge(since) }
        if !r.hasLanded { breakThrough() }
        if r.isLast { crumble(since - Self.raidImpact) }
        guard since > Self.raidImpact + (r.isLast ? Self.bossFall : Self.bossRetreat) else { return }
        raid = nil
        nextRaid = clock + Self.raidRest + dice.roll(0, 10_000)
        for b in fighters { b.nextBlow = time + dice.roll(400, 1400) }
    }

    private func startRaid() {
        guard let boss, party == nil, ultra == nil, handover == nil, cry == nil else { return }
        guard isBossDue || (!boss.isBeaten && clock > nextRaid && news.isEmpty && corners.contains(where: \.isAwake)) else { return }
        let isLast = isBossDue
        isBossDue = false
        raid = Raid(start: time, gather: time + (isLast ? Self.lastLength : Self.raidLength), isLast: isLast,
                    nextBlow: time + Self.raidEntry + 1200)
        if isLast { wake() }
        for b in fighters {
            letGo(b)
            b.nextBlow = time + dice.roll(Self.raidEntry - 100, Self.raidEntry + 900)
        }
        cry = Cry(shout: isLast ? .lastStand : .boss(boss.percent), team: 0, start: clock)
        burst(Self.bossX, 2, 40, 0x8E9196, 40)
        jolt(7)
    }

    private func wake() {
        for b in fighters where !corners[b.team].isOut { b.wokenUntil = time + 14_000 }
    }

    // MARK: It hits back

    private func stepBossBlow() {
        guard let r = raid else { return }
        guard let blow = r.blow else {
            guard time > r.nextBlow, time < r.gather - 1800 else { return }
            raid?.blow = BossBlow(isStamp: dice.chance(0.5), start: time, way: dice.chance(0.5) ? 1 : -1)
            return
        }
        let since = time - blow.start
        if blow.isStamp {
            if since > Self.stampAt, !blow.hasLanded { stamp() }
        } else if since > Self.gazeAt, since < Self.gazeEnd {
            burn(blow, since)
        }
        guard since > Self.gazeEnd + 200 else { return }
        raid?.blow = nil
        raid?.nextBlow = time + dice.roll(1300, 2300)
    }

    private func stamp() {
        raid?.blow?.hasLanded = true
        for side in [-1.0, 1] {
            let x = Self.bossX + side * 23
            burst(x, ground + 1, 24, 0x8E9196, 26)
            if ground < 1 { scars.append(Scar(x: x, half: 7, start: time)) }
        }
        for b in raiders where b.y < 15 { toss(b, up: 115) }
        jolt(9, hold: 70)
    }

    /// Where its look meets the floor.
    func gazeX(_ blow: BossBlow, _ since: Double) -> Double {
        Self.bossX + blow.way * (-52 + 104 * min(1, max(0, (since - Self.gazeAt) / (Self.gazeEnd - Self.gazeAt))))
    }

    private func burn(_ blow: BossBlow, _ since: Double) {
        let x = gazeX(blow, since)
        for _ in 0..<3 { spark(x, ground + 1, dice.roll(-50, 50), dice.roll(30, 110), dice.chance(0.4) ? 0xFFF3D0 : 0xE88A4A, 420, 140) }
        shake = max(shake, 2)
        for b in raiders where time > b.stunUntil && b.center.y < Self.bossEye {
            let beam = Self.bossX + (x - Self.bossX) * (Self.bossEye - b.center.y) / Self.bossEye
            if abs(b.center.x - beam) < 6 { toss(b, up: 80) }
        }
    }

    /// Off its feet, but unhurt: only the other tools' tokens cost health.
    private func toss(_ b: Fighter, up: Double) {
        letGo(b)
        (b.hurtAt, b.stunUntil, b.floatUntil, b.isGrounded) = (time, time + 420, 0, false)
        (b.vx, b.vy) = ((b.center.x < Self.bossX ? -1 : 1) * dice.roll(50, 100), up)
        stars.append(Star(x: b.center.x, y: b.center.y, size: 6, start: time))
    }

    // MARK: At it

    /// What a fighter does in a raid: run up, fly at the boss, land a string of hits and leap off again.
    func assail(_ b: Fighter, _ dt: Double) {
        guard let r = raid else { return }
        if time >= r.gather { return line(b, up: time - r.gather) }
        if let a = b.assault { return press(b, a) }
        if time > b.nextBlow, time < r.gather - 300 {
            let side = b.center.x < Self.bossX ? -1.0 : 1
            let hits: [Act] = dice.chance(0.5) ? [.jab, .cross, .kick, .smash] : [.jab, .cross, .jab, .uppercut, .kick]
            b.assault = Assault(x: Self.bossX + side * dice.roll(10, 16) - 7, y: max(ground, dice.roll(6, 44)), start: time,
                                tokens: takeBlow(b) ?? 0, script: isWild(b) ? hits + hits : hits)
            return
        }
        roam(b, dt)
    }

    private func press(_ b: Fighter, _ attack: Assault) {
        var a = attack
        let dx = a.x - b.x, dy = a.y - b.y, d = max(hypot(dx, dy), 1)
        b.face = b.center.x < Self.bossX ? 1 : -1
        b.floatUntil = time + 80
        guard let nextHit = a.nextHit else {
            (b.vx, b.vy) = (dx / d * 230, dy / d * 230)
            if d < 7 || time - a.start > 800 { a.nextHit = time }
            b.assault = a
            return
        }
        (b.vx, b.vy) = (dx * 4, dy * 4)
        guard time >= nextHit else { return }
        let act = a.script[a.count], x = b.center.x + b.face * 9, y = b.center.y + dice.roll(-3, 3)
        a.count += 1
        a.nextHit = time + 105 * (isWild(b) ? 0.7 : 1)
        b.assault = a
        swing(b, act)
        raid?.hurt(at: time)
        stars.append(Star(x: x, y: y, size: a.count == a.script.count ? 9 : 5, start: time))
        for i in 0..<5 {
            spark(x, y, dice.roll(-70, 10) * b.face, dice.roll(-20, 70), i.isMultiple(of: 2) ? color(b.team) : 0xFFF3D0, 320, 90)
        }
        if a.count == a.script.count { finish(b, a, x, y) }
    }

    private func finish(_ b: Fighter, _ a: Assault, _ x: Double, _ y: Double) {
        let power = a.tokens >= Self.ultraTokens ? 2 : a.tokens >= Self.specialTokens ? 1 : 0
        b.assault = nil
        energy[b.team] = min(1, energy[b.team] + Double(a.tokens) / Self.fullEnergy)
        tally(a.tokens, x: x, y: y + 6, team: b.team, power: power)
        burst(x, y, 9 + Double(power) * 8, color(b.team), 12 + power * 14)
        jolt(2 + Double(power) * 2, hold: power > 0 ? 70 : 30)
        (b.vx, b.vy, b.floatUntil, b.isGrounded) = (-b.face * 120, 75, 0, false)
        b.gesture = (.tumble, time + 300)
        b.nextBlow = time + dice.roll(450, 1300) * (isWild(b) ? 0.5 : 1)
    }

    /// Between two attacks they keep moving at the boss's sides.
    private func roam(_ b: Fighter, _ dt: Double) {
        let isFloating = style(b.team) == .pull
        if time > b.thinkAt {
            b.thinkAt = time + dice.roll(350, 900)
            b.side = dice.chance(0.25) ? -b.side : b.side
            (b.gap, b.high) = (dice.roll(22, 48), dice.roll(8, 40))
            if b.isGrounded, !isFloating, dice.chance(0.6) { b.vy = dice.roll(75, 118) }
        }
        let goal = min(max(Self.bossX + b.side * b.gap - 7, 4), Self.width - 18), pull = min(1, dt / 90)
        b.vx += (min(max((goal - b.x) * 5, -90), 90) - b.vx) * pull
        if isFloating { b.vy += (min(max((b.high - b.y) * 4, -60), 60) - b.vy) * pull }
        b.face = b.center.x < Self.bossX ? 1 : -1
    }

    // MARK: Together

    /// Everyone to a place of its own at the sides.
    private func line(_ b: Fighter, up since: Double) {
        guard since < Self.raidImpact, let i = raiders.firstIndex(where: { $0 === b }) else { return roam(b, 45) }
        let side = i.isMultiple(of: 2) ? -1.0 : 1, row = Double(i / 2 % 4), file = Double(i / 8)
        let x = Self.bossX - 7 + side * (46 - file * 9), y = 6 + row * 12
        (b.vx, b.vy, b.floatUntil) = ((x - b.x) * 7, (y - b.y) * 7, time + 80)
        b.face = -side
        b.gesture = (since < Self.raidCharge ? .windUp : .cast, time + 60)
    }

    private func charge(_ since: Double) {
        if since < Self.raidCharge {
            if cry == nil, since < 200, !raiders.isEmpty { cry = Cry(shout: .together, team: 0, start: clock) }
            for b in raiders {
                let a = dice.roll(0, 2 * .pi)
                spark(b.center.x + cos(a) * 12, b.center.y + sin(a) * 12, -cos(a) * 40, -sin(a) * 40, color(b.team), 280)
            }
        } else if !raiders.isEmpty {
            raid?.hurt(at: time)
            shake = max(shake, 4)
        }
    }

    /// The beams meet in the boss.
    private func breakThrough() {
        raid?.hasLanded = true
        let team = raiders
        guard !team.isEmpty else { return }
        for b in team {
            guard let tokens = takeBlow(b) else { continue }
            tally(tokens, x: Self.bossX + dice.roll(-16, 16), y: Self.bossHeart + dice.roll(0, 12), team: b.team, power: 1)
        }
        burst(Self.bossX, Self.bossHeart, 40, 0xFFF3D0, 60)
        for b in team { burst(Self.bossX, Self.bossHeart, 26, color(b.team), 14) }
        flashAt = clock
        jolt(10, hold: 120)
        slowUntil = clock + 500
    }

    /// It bursts here and there, then sinks behind the hills in a rain of gold.
    private func crumble(_ since: Double) {
        if since < Self.bossFall - 700, dice.chance(0.3) {
            burst(Self.bossX + dice.roll(-20, 20), dice.roll(6, 50), dice.roll(9, 18), dice.chance(0.5) ? 0xE88A4A : 0xDCB364, 16)
            jolt(5)
        }
        guard since > 500 else { return }
        if cry == nil, since < 700 { cry = Cry(shout: .bossDown, team: 0, start: clock) }
        for _ in 0..<2 {
            spark(dice.roll(4, Self.width - 4), dice.roll(52, 66), dice.roll(-8, 8), dice.roll(-20, 0),
                  dice.chance(0.35) ? 0xFFF3D0 : 0xDCB364, dice.roll(700, 1400), 45)
        }
        for b in raiders where b.gesture == nil { b.gesture = (.cheer, time + 500) }
    }
}
