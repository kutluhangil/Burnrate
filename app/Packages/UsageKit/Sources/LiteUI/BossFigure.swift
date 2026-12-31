import Foundation

/// The boss's body, moulded once from rounded limbs and blocks and then stamped like a character.
struct BossFigure {
    enum Arm: CaseIterable { case down, raised, struck }

    /// How it stands at a moment.
    struct Pose {
        var left = Arm.down
        var right = Arm.down
        /// Dots it breathes in, and those it has sunk behind the hills.
        var breath = 0
        var sink = 0
        var sway = 0
        /// How much of a hit's flash it wears, 0…1.
        var flash = 0.0
    }

    /// The columns of a part, with the boss in the middle one.
    private static let half = 35
    private static let columns = 2 * half + 1
    private static let rows = 60

    let eyes: [(x: Int, y: Int)]
    let glow: UInt32
    private let torso: Sprite
    private let head: Sprite
    private let arms: [Arm: [Sprite]]
    private let inks: Inks
    /// Its head alone, with the colours for it.
    let face: PixelArt
    let colors: [Character: UInt32]

    private static let all = Dictionary(uniqueKeysWithValues: WeekBoss.Kind.allCases.map { ($0, BossFigure($0)) })

    static func of(_ kind: WeekBoss.Kind) -> BossFigure { all[kind] ?? BossFigure(kind) }

    private init(_ kind: WeekBoss.Kind) {
        let plan = Plan.of(kind)
        torso = Self.mould([(plan.torso, false), (plan.torsoTrim, true)], plan.grain)
        head = Self.mould([(plan.head, false), (plan.headTrim, true)], plan.grain)
        arms = Dictionary(uniqueKeysWithValues: Arm.allCases.map { arm in
            (arm, [-1.0, 1].map { side in Self.mould([(plan.arm(arm).map { $0.mirrored(side) }, false)], plan.grain) })
        })
        (eyes, glow, inks) = (plan.eyes, plan.glow, Inks(plan.inks))
        colors = plan.inks.merging(["E": plan.glow]) { $1 }
        face = Self.face(head, plan.eyes)
    }

    private static func face(_ head: Sprite, _ eyes: [(x: Int, y: Int)]) -> PixelArt {
        PixelArt(rows: (34..<59).reversed().map { y in
            String((-14...14).map { x in
                eyes.contains { $0 == (x, y) } ? "E" : Character(UnicodeScalar(head.cells[(rows - 1 - y) * columns + x + half]))
            })
        })
    }

    func paint(_ r: inout Raster, _ pose: Pose) {
        let x = Int(Fight.bossX) - Self.half + pose.sway, y = -pose.sink
        let coat = pose.flash > 0 ? inks.tinted(0xFFF6E8, pose.flash) : inks
        r.stamp(torso, coat, x: x, y: y)
        r.stamp(head, coat, x: x, y: y - pose.breath)
        for (i, arm) in [pose.left, pose.right].enumerated() {
            if let sprite = arms[arm]?[i] { r.stamp(sprite, coat, x: x, y: y - pose.breath) }
        }
    }

    // MARK: The mould

    /// A limb with round ends, thinner or pointed at one of them, or a block with its corners cut.
    enum Piece {
        case limb(Double, Double, Double, Double, Double, Double)
        case block(left: Double, right: Double, low: Double, top: Double, cut: Double)

        func holds(_ x: Double, _ y: Double) -> Bool {
            switch self {
            case .limb(let x0, let y0, let x1, let y1, let r0, let r1):
                let dx = x1 - x0, dy = y1 - y0, length = max(dx * dx + dy * dy, 0.001)
                let k = min(1, max(0, ((x - x0) * dx + (y - y0) * dy) / length))
                return hypot(x - x0 - dx * k, y - y0 - dy * k) <= r0 + (r1 - r0) * k
            case .block(let left, let right, let low, let top, let cut):
                guard x >= left, x <= right, y >= low, y <= top else { return false }
                return min(x - left, right - x) + min(y - low, top - y) >= cut
            }
        }

        func mirrored(_ side: Double) -> Piece {
            switch self {
            case .limb(let x0, let y0, let x1, let y1, let r0, let r1): .limb(x0 * side, y0, x1 * side, y1, r0, r1)
            case .block(let left, let right, let low, let top, let cut):
                .block(left: side < 0 ? -right : left, right: side < 0 ? -left : right, low: low, top: top, cut: cut)
            }
        }
    }

    /// The light comes from the upper right, where the sun and the moon are.
    private static func mould(_ layers: [(pieces: [Piece], isTrim: Bool)], _ grain: (Int, Int) -> Bool) -> Sprite {
        var cells = [UInt8](repeating: UInt8(ascii: "."), count: columns * rows)
        for layer in layers {
            func holds(_ x: Int, _ y: Int) -> Bool { layer.pieces.contains { $0.holds(Double(x), Double(y)) } }
            let letters = Array((layer.isTrim ? "WCD" : "HAB").utf8)
            for y in 0..<rows {
                for x in -half...half where holds(x, y) {
                    let isEdge = !holds(x - 1, y) || !holds(x + 1, y) || !holds(x, y - 1) || !holds(x, y + 1)
                    let ink = isEdge && !layer.isTrim ? UInt8(ascii: "K") : !holds(x + 3, y + 3) ? letters[0]
                        : !holds(x - 3, y - 3) ? letters[2] : !layer.isTrim && grain(x, y) ? UInt8(ascii: "L") : letters[1]
                    cells[(rows - 1 - y) * columns + x + half] = ink
                }
            }
        }
        return Sprite(cells: cells, width: columns)
    }

    // MARK: The three of them

    private struct Plan {
        var torso: [Piece] = []
        var torsoTrim: [Piece] = []
        var head: [Piece] = []
        var headTrim: [Piece] = []
        /// How thick the arm and the fist are.
        let arm: (thick: Double, fist: Double)
        let eyes: [(x: Int, y: Int)]
        let glow: UInt32
        let inks: [Character: UInt32]
        let grain: (Int, Int) -> Bool

        /// The right one; the left one is its mirror.
        func arm(_ pose: Arm) -> [Piece] {
            let joints: [(x: Double, y: Double)] = switch pose {
            case .down: [(17, 30), (23, 20), (22, 10)]
            case .raised: [(17, 30), (26, 37), (23, 48)]
            case .struck: [(17, 28), (26, 17), (23, 5)]
            }
            return [.limb(joints[0].x, joints[0].y, joints[1].x, joints[1].y, arm.thick, arm.thick),
                    .limb(joints[1].x, joints[1].y, joints[2].x, joints[2].y, arm.thick, arm.fist)]
        }

        static func of(_ kind: WeekBoss.Kind) -> Plan {
            switch kind {
            case .golem: golem
            case .giant: giant
            case .robot: robot
            }
        }

        /// Both sides of a piece.
        private static func pair(_ piece: Piece) -> [Piece] { [piece, piece.mirrored(-1)] }

        /// Stone with fire in its cracks.
        private static var golem: Plan {
            Plan(
                torso: [.block(left: -15, right: 15, low: 13, top: 35, cut: 5), .block(left: -10, right: 10, low: 7, top: 16, cut: 2)]
                    + pair(.limb(15, 31, 16, 30, 7, 7)) + pair(.block(left: 4, right: 13, low: 0, top: 11, cut: 1)),
                head: [.block(left: -9, right: 9, low: 35, top: 49, cut: 4), .block(left: -10, right: 10, low: 44, top: 47, cut: 1)],
                headTrim: pair(.limb(7, 47, 13, 56, 2.6, 0.2)),
                arm: (5, 7), eyes: [(-5, 42), (-4, 42), (-3, 42), (3, 42), (4, 42), (5, 42), (-4, 41), (4, 41)], glow: 0xFFC46A,
                inks: ["H": 0x957C70, "A": 0x6A5650, "B": 0x4A3B39, "K": 0x211919, "L": 0xF08A4A,
                       "W": 0x7A6A66, "C": 0x544847, "D": 0x3C3333],
                grain: { x, y in abs(sin(Double(x) * 0.21 + sin(Double(y) * 0.34) * 1.5 + Double(y) * 0.05)) < 0.13 })
        }

        /// Blue skin, a beard of icicles and a crown of ice.
        private static var giant: Plan {
            Plan(
                torso: [.limb(0, 15, 0, 27, 12, 14)] + pair(.limb(15, 31, 16, 30, 6, 6)) + pair(.limb(8, 3, 8, 11, 4.5, 5)),
                torsoTrim: pair(.limb(15, 35, 18, 43, 3, 0.2)) + pair(.limb(19, 33, 25, 39, 2.5, 0.2)),
                head: [.limb(0, 40, 0, 43, 8, 7.5)],
                headTrim: pair(.limb(5, 48, 8, 55, 2.4, 0.2)) + pair(.limb(5, 36, 4, 29, 2.4, 0.2))
                    + [.limb(0, 49, 0, 58, 2.8, 0.2), .limb(0, 36, 0, 25, 3.4, 0.2)],
                arm: (4.4, 6), eyes: [(-4, 42), (-3, 42), (3, 42), (4, 42), (-4, 41), (4, 41)], glow: 0xD8FBFF,
                inks: ["H": 0xA6D2E8, "A": 0x6C9CBC, "B": 0x4A7494, "K": 0x1E3142, "L": 0x86B8D4,
                       "W": 0xF4FFFF, "C": 0xC8ECF8, "D": 0x94C8E0],
                grain: { x, y in (x * 5 + y * 3) % 17 == 0 })
        }

        /// Plates and rivets, one red eye and a reactor.
        private static var robot: Plan {
            Plan(
                torso: [.block(left: -14, right: 14, low: 14, top: 34, cut: 2), .block(left: -4, right: 4, low: 33, top: 37, cut: 0),
                        .block(left: -8, right: 8, low: 8, top: 15, cut: 1)]
                    + pair(.block(left: 12, right: 22, low: 26, top: 36, cut: 2))
                    + pair(.block(left: 4, right: 11, low: 0, top: 10, cut: 0)) + pair(.block(left: 3, right: 14, low: 0, top: 3, cut: 0)),
                torsoTrim: [.limb(0, 23, 0, 23, 4, 4)],
                head: [.block(left: -11, right: 11, low: 36, top: 49, cut: 2)],
                headTrim: [.limb(0, 50, 0, 54, 0.6, 0.6), .limb(0, 55, 0, 55, 1.6, 1.6)],
                arm: (4, 6.5),
                eyes: (41...44).flatMap { y in (-2...2).filter { abs($0) < 2 || y == 42 || y == 43 }.map { ($0, y) } }, glow: 0xFF5A4A,
                inks: ["H": 0xB4B8CC, "A": 0x7E8298, "B": 0x595D74, "K": 0x20222E, "L": 0x646880,
                       "W": 0xE4D0FF, "C": 0xB48CF0, "D": 0x8460C4],
                grain: { x, y in y % 7 == 0 || (x % 9 == 0 && y % 7 == 3) })
        }
    }
}
