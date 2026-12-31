import Foundation

/// How a tool fights.
enum FightStyle {
    /// Throws burning pots; its ultra is a ball of fire that leaves a pillar.
    case fire
    /// Sends rockets; its ultra is a beam across the arena.
    case beam
    /// Lifts and slams; its ultra is a hole that everyone falls into.
    case pull

    static func of(_ tool: String) -> FightStyle {
        switch tool {
        case "codex", "copilot": .beam
        case "antigravity": .pull
        default: .fire
        }
    }
}

/// One tool's side of the arena, as the numbers have it now.
struct Corner: Equatable {
    let tool: String
    var isAwake = false
    /// Sub-agents at work; each fights beside the tool.
    var agents = 0
    /// Its limit is used up and it waits for the reset.
    var isOut = false
    /// Over 90 % of its 5-hour limit.
    var isRaging = false
    /// A big model is at work.
    var hasAura = false
    /// Blows without a break.
    var combo = 0
    /// It won yesterday.
    var hasCrown = false
    /// It won last week.
    var hasBelt = false
    /// Its level, which gives it a belt of a colour.
    var level = 1
    var coat = Coat.own
}

/// One character in the arena: a tool or one of its sub-agents. Lengths are in arena dots, x to the
/// right and y up from the floor; times are the fight's milliseconds.
final class Fighter {
    static let width = 14.0
    static let height = 12.0

    enum Kind { case rush, special, whirl, ultra }

    /// A blow being thrown.
    final class Move {
        let kind: Kind
        weak var foe: Fighter?
        let tokens: Int64
        let start: Double
        var count = 0
        /// When a rush lands its next hit, once it reached its foe.
        var nextHit: Double?
        /// The hits of a rush, in turn.
        var script: [Act] = []
        var hasShot = false

        init(_ kind: Kind, at foe: Fighter, tokens: Int64, start: Double) {
            self.kind = kind
            self.foe = foe
            self.tokens = tokens
            self.start = start
        }
    }

    let team: Int
    /// 0 is the tool itself, the others its sub-agents.
    let number: Int
    var x: Double
    var y: Double
    var vx = 0.0
    var vy = 0.0
    /// 1 looks right, -1 left.
    var face: Double
    var health = 100.0
    var downUntil: Double?
    var stunUntil = 0.0
    /// Until then gravity leaves it alone.
    var floatUntil = 0.0
    var hurtAt = -1e9
    var nextBlow: Double
    var nextParry = 0.0
    var move: Move?
    /// The same against the week's boss.
    var assault: Fight.Assault?
    /// Tokens its tool used that it has not thrown yet.
    var owed: Int64 = 0
    var isGrounded = true
    var isSlammed = false
    /// What its body does for a moment, whatever else goes on.
    var gesture: (act: Act, until: Double)?
    /// All but beaten, it fights in a fury for a while; once until it goes down.
    var furyUntil = 0.0
    var hasSpentFury = false

    // The mouse.
    /// A sleeper that was hit stays up until then.
    var wokenUntil = 0.0
    var pokes = 0
    var pokedAt = -1e9
    /// Hit too often, it goes for whoever holds the mouse.
    var revenge: Revenge?
    var isHeld = false
    /// Thrown by the mouse and still flying.
    var isThrown = false

    struct Revenge { let start, x, y: Double }

    var trail: [(x: Double, y: Double)] = []

    // Where it means to go while no blow is due.
    weak var eye: Fighter?
    var thinkAt = 0.0
    var side = 1.0
    var gap = 14.0
    var high = 20.0

    var isDown: Bool { downUntil != nil }
    var isGone = false
    var center: (x: Double, y: Double) { (x + 7, y + 6) }

    init(team: Int, number: Int, x: Double, y: Double, face: Double, nextBlow: Double) {
        self.team = team
        self.number = number
        self.x = x
        self.y = y
        self.face = face
        self.nextBlow = nextBlow
    }

    func distance(to other: Fighter) -> Double { hypot(other.x - x, other.y - y) }
}

/// Random numbers that repeat for a seed, so that a fight can be tested and drawn again.
struct Dice: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func roll(_ low: Double = 0, _ high: Double = 1) -> Double { .random(in: low...high, using: &self) }
    mutating func chance(_ p: Double) -> Bool { roll() < p }
}
