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
    /// The arc a fist or a foot leaves behind.
    struct Smear { let x, y, face: Double; let act: Act; let start: Double }
    /// A star where a hit lands.
    struct Star { let x, y, size, start: Double }
    /// A bolt from the sky; its start is on the wall clock, like the glass's.
    struct Bolt { let x, y: Double; let seed: Int; let start: Double }
    /// Where a fighter hit the screen's glass.
    struct Crack { let x, y: Double; let start: Double }
    /// What a great blow left in the floor.
    struct Scar { let x, half, start: Double }
    /// Words across the arena.
    struct Cry { let shout: Shout; let team: Int; let start: Double }
    enum Shout: Equatable {
        case ultra(Skill), clash, rage
        /// A tool's name and its new level.
        case level(String, Int)
        case badge(Badge)
        /// What is left of the week's boss, in percent.
        case boss(Int)
        case lastStand, together, bossDown

        /// Milliseconds on the screen; news is there to be read.
        var length: Double {
            switch self {
            case .ultra, .clash, .rage, .together: 1000
            case .level, .badge, .boss, .lastStand, .bossDown: 2200
            }
        }
    }
    struct Ultra {
        let skill: Skill
        /// Both beams meet.
        let isClash: Bool
        let by: Fighter
        let foe: Fighter
        let tokens: Int64
        let start: Double
        var aim: (x: Double, y: Double)
        var heart: (x: Double, y: Double)
        var hasHit = false
        var count = 0
        /// The cuts of a stopped moment.
        var cuts: [Cut] = []
    }
    struct Cut { let x0, y0, x1, y1: Double }
    struct Pillar { let x, start: Double }
    /// The flame on its way from the old leader to the new one; `start` is on the wall clock.
    struct Handover { let from, to: Int; let start: Double }
    /// The day's end; the winner may be a tool that is not in the arena today.
    struct Party { let team: Int?; let until: Double }

    static let scarLength = 14_000.0
    static let glassLength = 2400.0
    static let handoverLength = 1500.0
    static let partyLength = 12_000.0

    private(set) var corners: [Corner] = []
    /// The team with the most points today; it burns.
    private(set) var leader: Int?
    /// Rows of lava over the floor in the day's last hour.
    private(set) var lava = 0.0
    private(set) var boss: WeekBoss?
    /// What its bar shows; it follows the real one slowly.
    var bossHealth = 1.0
    var raid: Raid?
    /// The next raid, on the wall clock.
    var nextRaid = 9000.0
    /// It is beaten, and its end waits for a quiet moment.
    var isBossDue = false
    var fighters: [Fighter] = []
    var shots: [Shot] = []
    var sparks: [Spark] = []
    var rings: [Ring] = []
    var numbers: [Number] = []
    var smears: [Smear] = []
    var stars: [Star] = []
    var bolts: [Bolt] = []
    var scars: [Scar] = []
    var glass: Crack?
    var cry: Cry?
    /// Bands that wait for their turn.
    var news: [Cry] = []
    /// Each tool's store for its next ultra, 0…1, filled by the tokens it throws.
    var energy: [Double] = []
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
    /// Until then, on the wall clock, everything moves slowly.
    var slowUntil = 0.0
    var pokedAt = -1e9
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
        corners.contains(where: \.isAwake) || party != nil || handover != nil || ultra != nil || raid != nil || isBossDue
            || !shots.isEmpty || !sparks.isEmpty || !rings.isEmpty || !numbers.isEmpty || !bolts.isEmpty
            || glass != nil || cry != nil || !news.isEmpty || fighters.contains(where: isStirring)
    }

    private func isStirring(_ b: Fighter) -> Bool {
        b.owed > 0 || b.isHeld || b.revenge != nil || time < b.wokenUntil || !b.isGrounded || (b.isDown && !corners[b.team].isOut)
    }

    func style(_ team: Int) -> FightStyle { .of(corners[team].tool) }
    func color(_ team: Int) -> UInt32 { ToolCharacter.of(corners[team].tool).color }
    /// The one that is the tool itself, not a sub-agent.
    func head(_ team: Int) -> Fighter? { fighters.first { $0.team == team && $0.number == 0 } }
    func foes(of b: Fighter) -> [Fighter] { fighters.filter { $0.team != b.team && !$0.isDown } }

    // MARK: Who is in

    func update(corners next: [Corner], leader: Int?, lava: Double, boss: WeekBoss? = nil) {
        let isFirst = corners.map(\.tool) != next.map(\.tool)
        if isFirst {
            fighters = []
            shots = []
            ultra = nil
            energy = Array(repeating: 0, count: next.count)
        }
        let angered = isFirst ? [] : next.indices.filter { next[$0].isRaging && next[$0].isAwake && !corners[$0].isRaging }
        corners = next
        self.leader = leader
        self.lava = lava
        if boss?.week != self.boss?.week { bossHealth = boss?.health ?? 1 }
        self.boss = boss
        muster(isFirst: isFirst)
        angered.forEach(transform)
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
        let slow = handover != nil ? dt * 0.3 : clock < slowUntil ? dt * 0.35 : dt
        time += slow
        stepUltra()
        stepRaid(slow)
        for b in fighters { step(b, isSlowed(b) ? slow * 0.22 : slow) }
        stepShots(slow)
        stepSparks(slow)
        rings.removeAll { time - $0.start >= $0.length }
        numbers.removeAll { time - $0.start >= $0.length }
        if let p = pillar, time - p.start > 600 { pillar = nil }
        smears.removeAll { time - $0.start > 130 }
        stars.removeAll { time - $0.start > 150 }
        scars.removeAll { time - $0.start > Self.scarLength }
        bolts.removeAll { clock - $0.start > 260 }
        if let c = cry, clock - c.start > c.shout.length { cry = nil }
        stepNews()
        if let g = glass, clock - g.start > Self.glassLength { glass = nil }
    }

    /// While an ultra charges, everyone but its own side is all but still.
    private func isSlowed(_ b: Fighter) -> Bool {
        guard let u = ultra, time - u.start < Self.charge else { return false }
        return b.team != u.by.team && !(u.isClash && b === u.foe)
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
