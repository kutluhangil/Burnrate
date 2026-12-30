import Foundation

/// What a fighter's body does.
enum Act: CaseIterable {
    case idle, run, hover, leap, fall, crouch
    case windUp, jab, cross, kick, uppercut, smash, block
    case cast, hurl, hurt, tumble, dangle, angry, cheer
}

/// A character with joints. Its body is the one from the menu bar; arms and legs are drawn for each
/// pose, and the body leans, ducks and stretches. A fighter is no larger than its character.
struct Puppet {
    /// One picture of an act. The body's fourteen columns start at `Puppet.margin`.
    struct Frame {
        let sprite: Sprite
        /// The crown's left end and height, and the belt's ends and height, from the character's corner.
        let crown: Crown
        let belt: Belt
    }

    struct Crown { let x, y: Int }
    struct Belt { var left, right: Int; let y: Int }

    /// Columns beside the body for arms and legs.
    static let margin = 8
    private static let width = ToolCharacter.width + 2 * margin
    private static let height = 17

    private let frames: [Act: [Frame]]

    init(_ tool: String) {
        let body = Body.of(tool)
        frames = Dictionary(uniqueKeysWithValues: Act.allCases.map { act in
            // Whoever floats has no foot to kick with.
            let pose = act == .kick && body.feet == nil ? .cross : act
            return (act, act == .tumble ? Self.turns(body) : Self.joints(pose).map { Self.draw(body, $0) })
        })
    }

    func frame(_ act: Act, _ beat: Int) -> Frame {
        // Every act has a picture; `idle` stands in only to keep this total.
        let all = frames[act] ?? frames[.idle] ?? []
        return all[wrap(beat, all.count)]
    }

    // MARK: Poses

    enum Eyes { case open, shut, angry }

    /// A pose, from a guard with the feet under the hips. Hands count from their shoulders, feet from
    /// their hips on the ground.
    struct Joints {
        /// Dots the head is ahead of the hips.
        var lean = 0.0
        /// Dots the body sinks or, below zero, rises.
        var dip = 0
        /// Rows the body gains or loses.
        var stretch = 0
        var front = (x: 4, y: 1)
        var back = (x: 5, y: 0)
        var frontFoot = (x: 1, y: 0)
        var backFoot = (x: -1, y: 0)
        var eyes = Eyes.open
    }

    private static func joints(_ act: Act) -> [Joints] {
        switch act {
        case .idle: [Joints(), Joints(dip: 1, front: (4, 2)), Joints(dip: 1, front: (4, 2)), Joints()]
        case .run: (0..<6).map(stride)
        case .hover: [Joints(lean: -2, front: (3, 2), back: (2, 1)), Joints(), Joints(lean: 3, front: (4, -1), back: (-3, 0))]
        case .leap: [Joints(lean: 1, stretch: 1, front: (3, 5), back: (-3, -2), frontFoot: (2, 2), backFoot: (-2, 0))]
        case .fall: [Joints(lean: -1, front: (4, 4), back: (-4, 4), frontFoot: (2, 1), backFoot: (-2, 0)),
                     Joints(lean: -1, front: (4, 5), back: (-4, 3), frontFoot: (2, 0), backFoot: (-2, 1))]
        case .crouch: [Joints(lean: 1, dip: 1, stretch: -2, front: (5, -2), back: (-4, -1), frontFoot: (3, 0), backFoot: (-3, 0))]
        case .windUp: [Joints(lean: -3, dip: 1, front: (2, 2), back: (-5, 1), frontFoot: (3, 0), backFoot: (-2, 0), eyes: .angry)]
        case .jab: [Joints(lean: 2, front: (9, 1), back: (1, 0), frontFoot: (3, 0), backFoot: (-3, 0), eyes: .angry)]
        case .cross: [Joints(lean: 4, front: (1, 1), back: (13, 1), frontFoot: (4, 0), backFoot: (-4, 0), eyes: .angry)]
        case .kick: [Joints(lean: -4, front: (-2, 2), back: (-4, 2), frontFoot: (10, 4), backFoot: (1, 0), eyes: .angry)]
        case .uppercut: [Joints(lean: 1, stretch: 2, front: (5, 9), back: (-3, -2), frontFoot: (2, 2), backFoot: (-1, 0), eyes: .angry)]
        case .smash: [Joints(lean: 5, front: (6, -4), back: (11, -4), frontFoot: (-1, 2), backFoot: (-4, 2), eyes: .angry)]
        case .block: [Joints(lean: -2, dip: 1, front: (4, 3), back: (8, 1), frontFoot: (3, 0), backFoot: (-3, 0), eyes: .shut)]
        case .cast: [Joints(lean: -1, front: (4, 7), back: (-4, 7), frontFoot: (3, 0), backFoot: (-3, 0), eyes: .angry),
                     Joints(lean: -1, dip: 1, front: (5, 8), back: (-5, 8), frontFoot: (3, 0), backFoot: (-3, 0), eyes: .angry)]
        case .hurl: [Joints(lean: 3, front: (8, 2), back: (12, 0), frontFoot: (4, 0), backFoot: (-4, 0), eyes: .angry),
                     Joints(lean: 2, front: (7, 2), back: (11, 0), frontFoot: (4, 0), backFoot: (-4, 0), eyes: .angry)]
        case .hurt: [Joints(lean: -4, front: (5, 3), back: (4, 5), frontFoot: (4, 2), backFoot: (1, 0), eyes: .shut)]
        case .tumble: []
        case .dangle: [Joints(front: (3, 5), back: (-3, 5), frontFoot: (3, 1), backFoot: (-1, 0), eyes: .shut),
                       Joints(front: (4, 4), back: (-4, 4), frontFoot: (0, 0), backFoot: (-3, 1), eyes: .shut)]
        case .angry: [Joints(lean: 1, front: (4, 6), back: (-2, -1), frontFoot: (2, 0), backFoot: (-2, 0), eyes: .angry),
                      Joints(lean: 2, dip: 1, front: (6, 4), back: (-2, -1), frontFoot: (2, 0), backFoot: (-2, 0), eyes: .angry)]
        case .cheer: [Joints(dip: 1, front: (4, 6), back: (-4, 6), frontFoot: (2, 0), backFoot: (-2, 0)),
                      Joints(stretch: 1, front: (3, 8), back: (-3, 8), frontFoot: (1, 0), backFoot: (-1, 0), eyes: .shut)]
        }
    }

    /// One of six pictures of a run: a foot swings forward in the air and pushes back on the ground.
    private static func stride(_ i: Int) -> Joints {
        func foot(_ phase: Double) -> (x: Int, y: Int) {
            (Int((cos(phase) * 4).rounded()), Int((max(0, -sin(phase)) * 2.6).rounded()))
        }
        let a = Double(i) / 6 * 2 * .pi, swing = Int((cos(a) * 4).rounded())
        return Joints(lean: 2, dip: i % 3 == 0 ? 1 : 0, front: (1 - swing, 0), back: (1 + swing, 0),
                      frontFoot: foot(a), backFoot: foot(a + .pi))
    }

    // MARK: Drawing

    /// The canvas a frame is drawn on, y up from the ground.
    private struct Sheet {
        var cells = [UInt8](repeating: 46, count: Puppet.width * Puppet.height)

        mutating func dot(_ x: Int, _ y: Int, _ ink: UInt8) {
            let column = x + Puppet.margin, row = Puppet.height - 1 - y
            guard (0..<Puppet.width).contains(column), (0..<Puppet.height).contains(row) else { return }
            cells[row * Puppet.width + column] = ink
        }

        /// A limb with its hand or foot at the far end.
        mutating func limb(from a: (x: Int, y: Int), to b: (x: Int, y: Int), _ ink: UInt8, end: UInt8, thick: Int) {
            let steps = max(abs(b.x - a.x), abs(b.y - a.y), 1)
            for i in 0...steps {
                let x = a.x + (b.x - a.x) * i / steps, y = a.y + (b.y - a.y) * i / steps
                for k in 0..<thick { dot(x + k, y, ink) }
            }
            for dx in 0...1 { for dy in 0..<(thick == 1 ? 2 : 1) { dot(b.x + dx, b.y + dy, end) } }
        }

        var sprite: Sprite {
            Sprite(cells: cells, width: Puppet.width)
        }
    }

    private static func draw(_ body: Body, _ j: Joints) -> Frame {
        var sheet = Sheet()
        let hips = max(body.hips - j.dip, 0)
        var rows = body.rows(eyes: j.eyes)
        let soft = rows.count - 2
        for _ in 0..<max(j.stretch, 0) { rows.insert(rows[soft], at: soft) }
        for _ in 0..<max(-j.stretch, 0) { rows.remove(at: rows.count - 2) }
        func shift(_ row: Int) -> Int { Int((j.lean * Double(row) / 9).rounded()) }
        let chest = hips + 2 + max(j.stretch, 0) / 2, dx = shift(2)
        let front = (x: body.shoulders.front + dx, y: chest), back = (x: body.shoulders.back + dx, y: chest)

        sheet.limb(from: back, to: (back.x + j.back.x, max(back.y + j.back.y, 0)), Body.shade, end: Body.glove, thick: 1)
        if let feet = body.feet {
            sheet.limb(from: (feet.back, hips), to: (feet.back + j.backFoot.x, j.backFoot.y), Body.shade, end: feet.ink, thick: 2)
            sheet.limb(from: (feet.front, hips), to: (feet.front + j.frontFoot.x, j.frontFoot.y), Body.coat, end: feet.ink, thick: 2)
        } else {
            for x in [3 + abs(j.dip), 10 - abs(j.dip)] { sheet.dot(x, max(hips - 1, 0), Body.lamp) }
        }
        var belt = Belt(left: ToolCharacter.width, right: 0, y: hips + 1)
        for (i, row) in rows.reversed().enumerated() {
            for (x, ink) in row.utf8.enumerated() where ink != 46 {
                sheet.dot(x + shift(i), hips + i, ink)
                if i == 1 { (belt.left, belt.right) = (min(belt.left, x + shift(i)), max(belt.right, x + shift(i))) }
            }
        }
        sheet.limb(from: front, to: (front.x + j.front.x, max(front.y + j.front.y, 0)), Body.coat, end: Body.glove, thick: 1)
        return Frame(sprite: sheet.sprite, crown: Crown(x: body.crown + shift(rows.count), y: hips + rows.count), belt: belt)
    }

    /// The character curled up, a quarter turn at a time.
    private static func turns(_ body: Body) -> [Frame] {
        let ball = draw(body, Joints(front: (3, -2), back: (4, -3), frontFoot: (3, 1), backFoot: (1, 1), eyes: .shut)).sprite
        return (0..<4).map { turn in
            var sheet = Sheet()
            for y in 0..<14 {
                for x in 0..<14 {
                    let (dx, dy) = (x * 2 - 13, y * 2 - 13)
                    let (fromX, fromY) = switch turn {
                    case 1: (-dy, dx)
                    case 2: (-dx, -dy)
                    case 3: (dy, -dx)
                    default: (dx, dy)
                    }
                    let column = (fromX + 13) / 2 + margin, row = height - 1 - (fromY + 13) / 2
                    sheet.dot(x, y, ball.cells[row * width + column])
                }
            }
            return Frame(sprite: sheet.sprite, crown: Crown(x: 4, y: 13), belt: Belt(left: 3, right: 9, y: 5))
        }
    }

    // MARK: Bodies

    private struct Feet { let front, back: Int; let ink: UInt8 }

    /// A character without arms and legs, facing right, ten rows from the hips up.
    private struct Body {
        static let coat = UInt8(ascii: "A"), shade = UInt8(ascii: "B"), glove = UInt8(ascii: "W"), lamp = UInt8(ascii: "Y")

        let art: [String]
        let hips = 2
        let shoulders: (front: Int, back: Int)
        /// None for a character that floats.
        let feet: Feet?
        let crown: Int

        func rows(eyes: Eyes) -> [String] {
            switch eyes {
            case .open: art
            case .shut: art.map { $0.replacing("E", with: "B").replacing("V", with: "D") }
            case .angry: art.map { $0.replacing("E", with: "R").replacing("V", with: "R") }
            }
        }

        static func of(_ tool: String) -> Body {
            switch tool {
            case "codex": robot
            case "antigravity": saucer
            case "gemini": rabbit
            case "copilot": penguin
            default: fox
            }
        }

        private static let fox = Body(art: [
            ".......A....A.",
            ".......AA..AA.",
            "WW.....AAAAAA.",
            "WAA....AEAAEA.",
            ".AAA...AAAAAA.",
            ".AAA...WWKKWW.",
            "..AA..AAWWWW..",
            "...AAAAAAAAA..",
            "...AAAAWWA....",
            "...AAAAWWA....",
        ], shoulders: (9, 4), feet: Feet(front: 8, back: 3, ink: shade), crown: 7)

        private static let robot = Body(art: [
            "......Y.......",
            "......B.......",
            "..AAAAAAAAA...",
            "..AKKKKKKKA...",
            "..AKKVKKKVA...",
            "..AKKKKKKKA...",
            "..AAAAAAAAA...",
            "...AAAAAAA....",
            "...AAYAYAA....",
            "...AAAAAAA....",
        ], shoulders: (9, 3), feet: Feet(front: 7, back: 3, ink: shade), crown: 3)

        private static let saucer = Body(art: [
            "....GGGGGG....",
            "...G......G...",
            "..G..AAAA..G..",
            "..G.AEAAEA.G..",
            "..G.AAAAAA.G..",
            "..GGGAAAAGGG..",
            ".AAAAAAAAAAAA.",
            "AAYAABAABAAYAA",
            ".AAAAAAAAAAAA.",
            "...BBBBBBBB...",
        ], shoulders: (12, 1), feet: nil, crown: 4)

        private static let rabbit = Body(art: [
            "...AA....AA...",
            "...AW....WA...",
            "...AW....WA...",
            "...AAAAAAAA...",
            "...AEAAAAEA...",
            "...AAAWWAAA...",
            "....AAAAAA....",
            "...AAAAAAAA...",
            "...AAWWWWAA...",
            "...AAAAAAAA...",
        ], shoulders: (10, 3), feet: Feet(front: 8, back: 4, ink: shade), crown: 4)

        private static let penguin = Body(art: [
            "....AAAAAA....",
            "...AAAAAAAA...",
            "..YYYYAAYYYY..",
            "..YWEYYYYWEY..",
            "..YYYYOOYYYY..",
            "...AAAOOAAA...",
            "..AAWWWWWWAA..",
            "...AWWWWWWA...",
            "...AWWWWWWA...",
            "...AAWWWWAA...",
        ], shoulders: (10, 3), feet: Feet(front: 8, back: 4, ink: UInt8(ascii: "O")), crown: 4)
    }
}
