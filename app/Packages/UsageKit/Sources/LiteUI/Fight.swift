import Foundation

/// The fight in the arena: who stands where, what flies and what bursts. The numbers come in as
/// `corners` and `blow`; between blows the fighters chase and parry, which counts for nothing.
final class Fight {
    static let width = 122.0
    static let top = 71.0
    /// As high as anyone jumps.
    static let ceiling = 49.0
    /// Rocks to stand on: left, right and height.
    static let rocks = [Rock(left: 11, right: 33, top: 19), Rock(left: 89, right: 111, top: 19), Rock(left: 49, right: 73, top: 34)]
    /// More sub-agents than this would only hide one another.
    static let mostAgents = 4

    struct Rock { let left, right, top: Double }
    struct Shot { let from: Fighter; let foe: Fighter; var x, y, vx, vy: Double; let tokens: Int64; let start: Double; let isLast: Bool }
    struct Spark { var x, y, vx, vy: Double; let rgb: UInt32; var life: Double; let weight: Double }
    struct Ring { let x, y, radius: Double; let rgb: UInt32; let start, length: Double }
    struct Number { let x, y: Double; let team: Int; let text: String; let pixel, start, length: Double }
    struct Ultra {
        let by: Fighter
        let foe: Fighter
        let tokens: Int64
        let start: Double
        var aim: (x: Double, y: Double)
        var heart: (x: Double, y: Double)
        var hasHit = false
    }
    struct Pillar { let x, start: Double }
    /// The flame on its way from the old leader to the new one; `start` is on the wall clock.
    struct Handover { let from, to: Int; let start: Double }
    /// The day's end; the winner may be a tool that is not in the arena today.
    struct Party { let team: Int?; let until: Double }

    static let handoverLength = 1500.0
    static let partyLength = 12_000.0

    private(set) var corners: [Corner] = []
    /// The team with the most points today; it burns.
    private(set) var leader: Int?
    /// Rows of lava over the floor in the day's last hour.
    private(set) var lava = 0.0
    var fighters: [Fighter] = []
    var shots: [Shot] = []
    var sparks: [Spark] = []
    var rings: [Ring] = []
    var numbers: [Number] = []
    var ultra: Ultra?
    var lastUltra = -1e9
    var pillar: Pillar?
    var handover: Handover?
    var party: Party?

    /// The fight's time, which slows down and holds; and the wall's, which does not. Milliseconds.
    private(set) var time = 0.0
    private(set) var clock = 0.0
    var shake = 0.0
    var heldUntil = 0.0
    var flashAt = -1e9
    var dice: Dice
    /// Throws blows of its own, for the sample data and pictures.
    let isShow: Bool

    init(seed: UInt64 = .random(in: 0 ... .max), isShow: Bool = false) {
        dice = Dice(seed: seed)
        self.isShow = isShow
    }

    /// Whether anything moves; at rest a frame now and then is enough.
    var isBusy: Bool {
        corners.contains(where: \.isAwake) || party != nil || handover != nil || ultra != nil || !shots.isEmpty || !sparks.isEmpty
            || !rings.isEmpty || !numbers.isEmpty
            || fighters.contains { $0.owed > 0 || !$0.isGrounded || ($0.isDown && !corners[$0.team].isOut) }
    }

    func style(_ team: Int) -> FightStyle { .of(corners[team].tool) }
    func color(_ team: Int) -> UInt32 { ToolCharacter.of(corners[team].tool).color }
    /// The one that is the tool itself, not a sub-agent.
    func head(_ team: Int) -> Fighter? { fighters.first { $0.team == team && $0.number == 0 } }
    func foes(of b: Fighter) -> [Fighter] { fighters.filter { $0.team != b.team && !$0.isDown } }

    // MARK: Who is in

    func update(corners next: [Corner], leader: Int?, lava: Double) {
        let isFirst = corners.map(\.tool) != next.map(\.tool)
        if isFirst {
            fighters = []
            shots = []
            ultra = nil
        }
        corners = next
        self.leader = leader
        self.lava = lava
        muster(isFirst: isFirst)
    }

    private func muster(isFirst: Bool) {
        func wanted(_ team: Int) -> Int { corners[team].isAwake ? min(corners[team].agents, Self.mostAgents) : 0 }
        for b in fighters where b.number > wanted(b.team) {
            b.isGone = true
            if b.owed > 0 { head(b.team)?.owed += b.owed }
            burst(b.center.x, b.center.y, 8, 0x8E9196, 12)
        }
        fighters.removeAll(where: \.isGone)
        for team in corners.indices {
            for number in 0...wanted(team) where !fighters.contains(where: { $0.team == team && $0.number == number }) {
                let slot = Self.width / Double(corners.count)
                let beside = number == 0 ? 0 : (number.isMultiple(of: 2) ? -1.0 : 1) * 9 * Double(number)
                let x = min(max((Double(team) + 0.5) * slot - 7 + beside, 1), Self.width - 15)
                let b = Fighter(team: team, number: number, x: x, y: isFirst ? 0 : 68, face: team * 2 >= corners.count ? -1 : 1,
                                nextBlow: time + dice.roll(400, 1600))
                if !isFirst {
                    b.vy = -130
                    b.stunUntil = time + 600
                    b.isGrounded = false
                }
                fighters.append(b)
            }
        }
    }

    // MARK: A frame

    func step(_ wall: Double) {
        clock += wall
        let dt = min(wall, 60)
        shake *= pow(0.9, dt / 40)
        if shake < 0.3 { shake = 0 }
        stepParty(dt)
        if let h = handover, clock > h.start + Self.handoverLength { land(h) }
        // A heavy blow holds the picture for a moment.
        guard clock >= heldUntil else { return }
        let slow = handover == nil ? dt : dt * 0.3
        time += slow
        stepUltra()
        let isCharging = ultra.map { time - $0.start < 1000 } ?? false
        for b in fighters { step(b, isCharging && b !== ultra?.by ? slow * 0.22 : slow) }
        stepShots(slow)
        stepSparks(slow)
        rings.removeAll { time - $0.start >= $0.length }
        numbers.removeAll { time - $0.start >= $0.length }
        if let p = pillar, time - p.start > 600 { pillar = nil }
    }

    private func stepSparks(_ dt: Double) {
        let s = dt / 1000
        for i in sparks.indices {
            sparks[i].life -= dt
            sparks[i].x += sparks[i].vx * s
            sparks[i].y += sparks[i].vy * s
            sparks[i].vy -= sparks[i].weight * s
            if sparks[i].y < 0, sparks[i].weight > 0 {
                sparks[i].y = 0
                sparks[i].vy *= -0.3
            }
        }
        sparks.removeAll { $0.life <= 0 }
    }

    private func step(_ b: Fighter, _ dt: Double) {
        let corner = corners[b.team], isAwake = corner.isAwake || b.owed > 0
        if corner.isOut, party == nil {
            b.downUntil = time + 400
            b.move = nil
        }
        if party == nil, let until = b.downUntil, time > until { drop(b) }
        let isReady = isAwake && !b.isDown && party == nil && time > b.stunUntil
        if isReady {
            if let move = b.move {
                if move.kind != .ultra { perform(b, move) }
            } else if time > b.nextBlow, let tokens = takeBlow(b) {
                attack(b, tokens)
            } else {
                wander(b, dt)
            }
        }
        if b.health < 100, !b.isDown { b.health = min(100, b.health + dt * 0.002) }
        fall(b, dt, isReady: isReady)
        b.trail.insert((b.x, b.y), at: 0)
        if b.trail.count > 6 { b.trail.removeLast() }
    }

    /// What it throws next, if anything is due.
    private func takeBlow(_ b: Fighter) -> Int64? {
        let rage = corners[b.team].isRaging ? 0.5 : 1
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
    private var ground: Double { max(0, lava - 2) }

    private func touchDown(_ b: Fighter, isReady: Bool) {
        if b.vy < -110 {
            burst(b.center.x, ground, b.isSlammed ? 18 : 9, lava > 1 ? 0xE88A4A : 0x8E9196, b.isSlammed ? 24 : 8)
            jolt(b.isSlammed ? 6 : 2, hold: b.isSlammed ? 60 : 0)
        }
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
        let isFloating = style(b.team) == .pull, pace = corners[b.team].isRaging ? 1.5 : 1.0
        if b.eye == nil || b.eye?.isGone == true || b.eye?.isDown == true || time > b.thinkAt {
            b.eye = pick(for: b)
            b.thinkAt = time + dice.roll(350, 1050) / pace
            b.side = dice.chance(0.5) ? -1 : 1
            b.gap = dice.roll(10, 32)
            b.high = dice.roll(8, 44)
            if b.isGrounded, !isFloating, dice.chance(0.75) {
                b.vy = dice.roll(75, 122)
                for k in 0..<4 { spark(b.center.x, b.y, (Double(k) - 1.5) * 14, 8, 0x6A6D75, 260) }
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

    /// Whom it goes for: mostly the nearest, and rather someone awake.
    func pick(for b: Fighter) -> Fighter? {
        let all = foes(of: b), awake = all.filter { corners[$0.team].isAwake }
        let pool = (!awake.isEmpty && dice.chance(0.8) ? awake : all).sorted { $0.distance(to: b) < $1.distance(to: b) }
        return dice.chance(0.6) ? pool.first : pool.randomElement(using: &dice)
    }

}

// MARK: Sparks and shakes

extension Fight {
    func burst(_ x: Double, _ y: Double, _ radius: Double, _ rgb: UInt32, _ count: Int) {
        rings.append(Ring(x: x, y: y, radius: radius, rgb: rgb, start: time, length: 200 + radius * 16))
        for i in 0..<count {
            let a = dice.roll(0, 2 * .pi), v = 20 + dice.roll() * radius * 6
            spark(x, y, cos(a) * v, sin(a) * v + 15, i.isMultiple(of: 3) ? 0xFFF3D0 : rgb, dice.roll(250, 700), 110)
        }
    }

    // swiftlint:disable:next function_parameter_count
    func spark(_ x: Double, _ y: Double, _ vx: Double, _ vy: Double, _ rgb: UInt32, _ life: Double, _ weight: Double = 0) {
        guard sparks.count < 300 else { return }
        sparks.append(Spark(x: x, y: y, vx: vx, vy: vy, rgb: rgb, life: life, weight: weight))
    }

    func jolt(_ strength: Double, hold: Double = 0) {
        shake = max(shake, strength)
        heldUntil = max(heldUntil, clock + hold)
    }
}
