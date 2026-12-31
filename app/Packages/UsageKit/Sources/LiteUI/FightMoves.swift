import Foundation

/// The blows: few tokens are a rush, more the tool's own attack and a great many its ultra.
extension Fight {
    static let specialTokens: Int64 = 250_000
    static let ultraTokens: Int64 = 800_000
    /// Milliseconds between two ultras, so that one stays an event.
    static let ultraRest = 20_000.0

    /// A tool used `tokens`: its fighters share them.
    func blow(team: Int, tokens: Int64) {
        let crew = fighters.filter { $0.team == team && !$0.isDown }
        guard tokens > 0, !crew.isEmpty else { return }
        for b in crew {
            b.owed += tokens / Int64(crew.count)
            b.nextBlow = min(b.nextBlow, time + dice.roll(0, 900))
        }
    }

    /// Tokens that fill a tool's store for an ultra.
    static let fullEnergy = 4_000_000.0

    func attack(_ b: Fighter, _ tokens: Int64) {
        guard let foe = pick(for: b) else { return }
        energy[b.team] = min(1, energy[b.team] + Double(tokens) / Self.fullEnergy)
        let rest = corners[b.team].isRaging ? Self.ultraRest * 0.6 : Self.ultraRest
        let isDue = tokens >= Self.ultraTokens || energy[b.team] >= 1
        b.face = foe.x >= b.x ? 1 : -1
        if isDue, ultra == nil, time - lastUltra > rest { return unleash(b, foe, tokens) }
        let kind: Fighter.Kind = tokens < Self.specialTokens ? .rush : dice.chance(0.45) ? .whirl : .special
        let move = Fighter.Move(kind, at: foe, tokens: tokens, start: time)
        if kind == .rush { move.script = script(tokens, isWild: isWild(b)) }
        b.move = move
    }

    /// More tokens, a longer string of hits; the long one ends in the air.
    private func script(_ tokens: Int64, isWild: Bool) -> [Act] {
        if isWild || tokens >= 120_000 { return [.jab, .cross, .kick, .uppercut, .jab, .cross, .smash] }
        return dice.chance(0.5) ? [.jab, .cross, .kick] : [.jab, .cross, .jab, .uppercut]
    }

    func parry(_ b: Fighter, _ foe: Fighter) {
        b.nextParry = time + 500
        foe.nextParry = time + 500
        swing(b, [.jab, .cross, .kick].randomElement(using: &dice) ?? .jab)
        if foe.move == nil { foe.gesture = (.block, time + 180) }
        let x = (b.x + foe.x) / 2 + 7, y = (b.y + foe.y) / 2 + 6
        for i in 0..<9 { spark(x, y, dice.roll(-65, 65), dice.roll(-65, 65), i.isMultiple(of: 2) ? 0xDCB364 : 0xFFF3D0, 220) }
        b.vx = -b.face * 60
        if foe.move == nil { foe.vx = b.face * 60 }
        if style(b.team) != .pull { b.vy = 45 }
    }

    /// A punch or a kick, with the arc it cuts through the air.
    func swing(_ b: Fighter, _ act: Act) {
        b.gesture = (act, time + 130)
        smears.append(Smear(x: b.center.x, y: b.y + 4, face: b.face, act: act, start: time))
    }

    func perform(_ b: Fighter, _ move: Fighter.Move) {
        guard let foe = move.foe, !foe.isGone, !foe.isHeld, !foe.isDown || move.hasShot else {
            b.move = nil
            return
        }
        switch (move.kind, style(b.team)) {
        case (.rush, _): rush(b, foe, move)
        case (.whirl, _): whirl(b, foe, move)
        case (.special, .pull): slam(b, foe, move)
        case (.special, _): volley(b, foe, move)
        case (.ultra, _): break
        }
    }

    private func rush(_ b: Fighter, _ foe: Fighter, _ move: Fighter.Move) {
        let dx = foe.x - b.x, dy = foe.y - b.y, d = max(hypot(dx, dy), 1), since = time - move.start
        guard let nextHit = move.nextHit else {
            b.face = dx >= 0 ? 1 : -1
            if d > 13, since < 900 {
                let v = since < 110 ? -20.0 : 210
                b.gesture = since < 110 ? (.windUp, time + 60) : nil
                b.vx = dx / d * v
                b.vy = dy / d * v
                b.floatUntil = time + 60
            } else {
                move.nextHit = time
            }
            return
        }
        guard time >= nextHit, move.count < move.script.count else { return }
        let act = move.script[move.count], isLast = move.count == move.script.count - 1, pace = isWild(b) ? 0.7 : 1
        move.count += 1
        move.nextHit = time + (act == .uppercut ? 210 : 95) * pace
        (b.x, b.y, b.vx, b.vy) = (min(max(foe.x - b.face * 12, 1), Self.width - 15), foe.y, 0, 0)
        b.floatUntil = time + 160
        swing(b, act)
        for i in 0..<6 {
            spark(foe.center.x, foe.center.y, dice.roll(-18, 72) * b.face, dice.roll(-36, 54),
                  i.isMultiple(of: 2) ? color(b.team) : 0xFFF3D0, 260, 60)
        }
        stars.append(Star(x: foe.center.x - b.face * 4, y: foe.center.y + dice.roll(-3, 3), size: isLast ? 9 : 5, start: time))
        (foe.vx, foe.vy, foe.hurtAt, foe.stunUntil, foe.floatUntil) = (0, 0, time, time + 280, time + 160)
        guard isLast else {
            if act == .uppercut {
                // Up they go together, and the rest lands in the air.
                (foe.vy, foe.floatUntil) = (130, time + 240)
                (b.vy, b.floatUntil) = (130, time + 240)
            }
            return
        }
        finish(b, foe, move, with: act)
    }

    private func finish(_ b: Fighter, _ foe: Fighter, _ move: Fighter.Move, with act: Act) {
        foe.floatUntil = 0
        strike(b, foe, move.tokens, b.face, power: 0)
        switch act {
        case .smash: (foe.vx, foe.vy, foe.isSlammed) = (b.face * 25, -230, true)
        case .uppercut: (foe.vx, foe.vy) = (b.face * 30, 120)
        default: (foe.vx, foe.vy) = (b.face * 120, 40)
        }
        burst(foe.center.x, foe.center.y, 9, color(b.team), 14)
        jolt(3, hold: 70)
        b.vx = -b.face * 40
        b.vy = 40
        b.move = nil
    }

    /// Spins into its foe like a top and drags it along.
    private func whirl(_ b: Fighter, _ foe: Fighter, _ move: Fighter.Move) {
        let since = time - move.start, d = b.distance(to: foe)
        b.gesture = (.tumble, time + 60)
        b.floatUntil = time + 80
        b.vx += ((foe.x > b.x ? 175 : -175) - b.vx) * 0.12
        b.vy = (max(foe.y, 3) - b.y) * 6
        spark(b.center.x - b.vx / 25, b.center.y + dice.roll(-6, 6), -b.vx * 0.2, dice.roll(-10, 30), color(b.team), 300)
        if d < 14, time >= move.nextHit ?? 0 {
            move.nextHit = time + 110
            move.count += 1
            stars.append(Star(x: foe.center.x, y: foe.center.y, size: 5, start: time))
            (foe.hurtAt, foe.stunUntil, foe.floatUntil) = (time, time + 240, time + 130)
            (foe.vx, foe.vy) = (b.vx * 0.9, 34)
            jolt(1.5)
        }
        guard move.count >= 6 || since > 1500 else { return }
        foe.floatUntil = 0
        strike(b, foe, move.tokens, b.vx >= 0 ? 1 : -1, power: 1)
        burst(foe.center.x, foe.center.y, 14, color(b.team), 24)
        jolt(4, hold: 80)
        b.vx *= -0.3
        b.vy = 60
        b.move = nil
    }

    /// Takes hold of its foe, carries it up and throws it down.
    private func slam(_ b: Fighter, _ foe: Fighter, _ move: Fighter.Move) {
        let since = time - move.start
        b.vx = (foe.x - b.x) * 6
        b.vy = (foe.y + 22 - b.y) * 6
        b.floatUntil = time + 80
        foe.stunUntil = time + 200
        foe.floatUntil = time + 80
        b.gesture = (.cast, time + 60)
        foe.gesture = (.dangle, time + 60)
        if since.truncatingRemainder(dividingBy: 200) < 60 { foe.hurtAt = time }
        foe.vx = 0
        foe.vy = since < 750 ? (33 - foe.y) * 5 : 0
        guard since > 850 else { return }
        strike(b, foe, move.tokens, b.face, power: 1)
        foe.vx = b.face * 25
        foe.vy = -230
        foe.isSlammed = true
        b.move = nil
        jolt(2, hold: 60)
    }

    /// Six shots that find their foe; the last one carries the tokens.
    private func volley(_ b: Fighter, _ foe: Fighter, _ move: Fighter.Move) {
        let since = time - move.start, isRocket = style(b.team) == .beam
        b.vx *= 0.9
        b.floatUntil = time + 80
        b.vy = (min(42, foe.y + 16) - b.y) * 5
        b.face = foe.x >= b.x ? 1 : -1
        if since > 220 + Double(move.count) * 95, move.count < 6 {
            move.count += 1
            move.hasShot = true
            b.gesture = (.hurl, time + 90)
            shots.append(Shot(from: b, foe: foe, x: b.center.x + b.face * 6, y: b.y + 7,
                              vx: b.face * (isRocket ? 20 : 90) + dice.roll(-30, 30),
                              vy: isRocket ? dice.roll(90, 130) : dice.roll(-20, 50),
                              tokens: move.count == 6 ? move.tokens : 0, start: time, isLast: move.count == 6))
        }
        if since > 900 { b.move = nil }
    }

    func stepShots(_ dt: Double) {
        let s = dt / 1000
        var flying: [Shot] = []
        for var m in shots {
            let age = time - m.start, dx = m.foe.center.x - m.x, dy = m.foe.center.y - m.y, d = max(hypot(dx, dy), 1)
            let pull = min(1, age / 420) * 0.3, isRocket = style(m.from.team) == .beam
            m.vx += (dx / d * 170 - m.vx) * pull
            m.vy += (dy / d * 170 - m.vy) * pull
            m.x += m.vx * s
            m.y += m.vy * s
            spark(m.x, m.y, 0, 6, isRocket ? 0x6A6D75 : 0xE0705A, 230)
            guard d < 6 || age > 1600 else {
                flying.append(m)
                continue
            }
            let way = m.vx < 0 ? -1.0 : 1
            burst(m.x, m.y, m.isLast ? 14 : 5, isRocket ? color(m.from.team) : 0xE88A4A, m.isLast ? 26 : 6)
            if m.isLast {
                strike(m.from, m.foe, m.tokens, way, power: 1)
                jolt(4, hold: 70)
            } else if !m.foe.isDown {
                (m.foe.hurtAt, m.foe.stunUntil, m.foe.vy) = (time, time + 180, 12)
                m.foe.vx += way * 12
                jolt(1)
            }
        }
        shots = flying
    }

    /// A blow lands: the number flies up, the foe flies off and may go down.
    func strike(_ b: Fighter, _ foe: Fighter, _ tokens: Int64, _ way: Double, power: Int) {
        guard !foe.isGone, !foe.isDown else { return }
        let force = Double(power)
        foe.hurtAt = time
        foe.stunUntil = time + 300 + force * 260
        if foe.move?.kind != .ultra { letGo(foe) }
        foe.vx = way * (55 + force * 45)
        foe.vy = 45 + force * 28
        foe.health -= tokens > 0 ? 10 + 34 * min(1, Double(tokens) / 1.2e6) : force * 5
        tally(tokens, x: foe.center.x, y: foe.y + 15, team: b.team, power: power)
        guard foe.health <= 0 else {
            if foe.health < 30, !foe.hasSpentFury, corners[foe.team].isAwake { enrage(foe) }
            return
        }
        foe.health = 0
        foe.downUntil = time + 2800
        foe.move = nil
        burst(foe.center.x, foe.center.y, 16, 0xE88A4A, 34)
        jolt(5, hold: 90)
        slowUntil = clock + 600
    }

    /// The tokens of a blow fly up, above those that already do.
    func tally(_ tokens: Int64, x: Double, y: Double, team: Int, power: Int) {
        guard tokens >= 1000 else { return }
        let near = numbers.count { time - $0.start < 500 && abs($0.x - x) < 16 }
        numbers.append(Number(x: x, y: y + Double(near) * 6, team: team, text: Self.short(tokens), pixel: [1.7, 2.1, 3.4][power],
                              start: time, length: 900 + Double(power) * 350))
    }

    /// All but beaten, it gathers what is left and fights on faster.
    private func enrage(_ b: Fighter) {
        b.hasSpentFury = true
        b.furyUntil = time + 8000
        b.gesture = (.angry, time + 500)
        b.nextBlow = min(b.nextBlow, time + 700)
        burst(b.center.x, b.center.y, 16, color(b.team), 24)
        numbers.append(Number(x: b.center.x, y: b.y + 20, team: b.team, text: L("FURY!"), pixel: 2, start: time, length: 1200))
    }

    /// The 5-hour limit is all but gone: the whole team turns red, and the ground feels it.
    func transform(team: Int) {
        guard let b = head(team), party == nil else { return }
        cry = Cry(shout: .rage, team: team, start: clock)
        for mate in fighters where mate.team == team && !mate.isDown { mate.gesture = (.angry, time + 900) }
        for foe in foes(of: b) where foe.distance(to: b) < 45 {
            (foe.vx, foe.vy, foe.stunUntil, foe.hurtAt) = (foe.x < b.x ? -120 : 120, 70, time + 500, time)
        }
        burst(b.center.x, b.center.y, 34, 0xE0202A, 50)
        burst(b.center.x, b.center.y, 18, 0xFFF3D0, 16)
        scars.append(Scar(x: b.center.x, half: 9, start: time))
        flashAt = clock
        jolt(9, hold: 90)
    }

    static func short(_ tokens: Int64) -> String {
        tokens >= 1_000_000 ? (Double(tokens) / 1e6).formatted(.number.precision(.fractionLength(1)).grouping(.never)) + "M"
            : "\(tokens / 1000)K"
    }

    // MARK: The day's turns

    /// A limit that was all but gone started over: the tool bursts out of the ground.
    func rise(team: Int) {
        guard let b = head(team) else { return }
        (b.downUntil, b.health, b.move, b.x, b.y, b.vx, b.vy) = (nil, 100, nil, min(max(b.x, 20), Self.width - 34), 1, 0, 150)
        b.floatUntil = time + 120
        b.stunUntil = time + 700
        b.isGrounded = false
        burst(b.center.x, 1, 34, color(team), 60)
        burst(b.center.x, 1, 20, 0xFFF3D0, 20)
        for i in 0..<30 {
            spark(b.center.x + dice.roll(-10, 10), 1, dice.roll(-60, 60), dice.roll(60, 160),
                  i.isMultiple(of: 2) ? 0x4A4D55 : 0x8E9196, 900, 150)
        }
        for foe in foes(of: b) where abs(foe.x - b.x) < 34 {
            (foe.vx, foe.vy, foe.stunUntil, foe.hurtAt) = (foe.x < b.x ? -110 : 110, 90, time + 700, time)
        }
        pillar = Pillar(x: b.center.x, start: time)
        flashAt = clock
        jolt(9, hold: 80)
    }

    /// The lead changed: everything slows down while the flame crosses over.
    func passFlame(from: Int, to: Int) {
        guard party == nil, head(from) != nil, head(to) != nil else { return }
        handover = Handover(from: from, to: to, start: clock)
    }

    func land(_ h: Handover) {
        handover = nil
        guard let b = head(h.to) else { return }
        burst(b.center.x, b.center.y, 18, color(h.to), 30)
        jolt(4)
    }

    /// Midnight: the winner in the middle, the others laid out at the sides.
    func celebrate(team winner: Int?) {
        party = Party(team: winner, until: clock + Self.partyLength)
        (shots, numbers, ultra, pillar, handover, raid) = ([], [], nil, nil, nil, nil)
        jolt(8)
        for b in fighters {
            b.assault = nil
            (b.move, b.hurtAt, b.floatUntil, b.vx, b.vy, b.y, b.owed) = (nil, -1e9, 0, 0, 0, 0, 0)
            b.isGrounded = true
            b.health = 100
            let row = Double(b.number)
            if b.team == winner {
                b.downUntil = nil
                b.x = 54 + (b.number.isMultiple(of: 2) ? -1 : 1) * (row / 2).rounded(.up) * 15
            } else {
                b.x = b.team == ((winner ?? 0) + 1) % corners.count ? 8 + row * 7 : 100 - row * 7
            }
        }
    }

    func endParty() {
        party = nil
        for b in fighters {
            b.health = 100
            b.downUntil = nil
            b.nextBlow = time + dice.roll(600, 2100)
        }
    }

    func stepParty(_ dt: Double) {
        guard let party else { return }
        if clock > party.until { return endParty() }
        guard dice.chance(dt / 440) else { return }
        let inks: [UInt32] = [party.team.map { color($0) } ?? 0xF2EEE6, 0xDCB364, 0xF2EEE6]
        let rgb = inks.randomElement(using: &dice) ?? 0xDCB364
        burst(dice.roll(10, Self.width - 10), dice.roll(32, 60), 13, rgb, 20)
    }
}
