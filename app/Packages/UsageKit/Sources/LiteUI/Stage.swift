import CoreGraphics

/// One frame of the street: each tool's character in its own slot, at work or asleep.
struct Stage {
    struct Player: Equatable {
        let tool: String
        let isWorking: Bool
    }

    static let cols = 92
    /// The feet stand on the last row.
    static let rows = 20
    static let pitch: CGFloat = 4
    static let size = CGSize(width: CGFloat(cols) * pitch, height: CGFloat(rows) * pitch)
    /// Frames a coin takes to rise and go.
    static let coinFrames = 8
    /// Room kept beside a sleeper, so that its snores stay on the street.
    private static let snoreWidth = 8
    /// The row under the feet.
    private static let ground = rows

    /// The ink of every dot, row by row; nil is unlit.
    private(set) var dots: [UInt32?] = Array(repeating: nil, count: cols * rows)

    /// `coin` is the frame of the coin that a finished turn or a click tosses up, over the first
    /// character at work.
    init(crew: [Player], tick: Int, coin: Int? = nil) {
        let slot = Self.cols / max(crew.count, 1)
        let tossed = crew.firstIndex(where: \.isWorking) ?? 0
        for (i, player) in crew.enumerated() {
            let character = ToolCharacter.of(player.tool)
            let span = ToolCharacter.width + (player.isWorking ? Self.propWidth(player.tool) : Self.snoreWidth)
            let left = i * slot + (slot - span) / 2
            let coin = i == tossed ? coin : nil
            let jump = Self.jump(coin)
            if player.isWorking {
                // Neighbours are out of step, so the street does not beat as one.
                let step = tick / 2 + i
                drawProp(player.tool, x: left + ToolCharacter.width, tick: tick)
                draw(character.working(step), character.inks, x: left, bottom: Self.ground - 1 - character.lift(step) - jump)
            } else {
                draw(jump > 0 ? character.working(1) : character.asleep, character.inks, x: left, bottom: Self.ground - 1 - jump)
                // Asleep at the working rate would snore too fast.
                let breath = crew.contains(where: \.isWorking) ? tick / 5 : tick
                if coin == nil { drawSnore(x: left + ToolCharacter.width, tick: breath + i * 3) }
            }
            drawCoin(coin, x: left + ToolCharacter.width / 2 - 1)
        }
    }

    func eachDot(_ body: (_ x: Int, _ y: Int, _ rgb: UInt32) -> Void) {
        for (i, rgb) in dots.enumerated() {
            if let rgb { body(i % Self.cols, i / Self.cols, rgb) }
        }
    }

    private mutating func put(_ x: Int, _ y: Int, _ rgb: UInt32) {
        guard x >= 0, y >= 0, x < Self.cols, y < Self.ground else { return }
        dots[y * Self.cols + x] = rgb
    }

    private mutating func draw(_ art: PixelArt, _ inks: [Character: UInt32] = PixelArt.inks, x: Int, bottom: Int) {
        let top = bottom - art.height + 1
        art.eachDot(inks: inks) { put(x + $0, top + $1, $2) }
    }

    private static func jump(_ coin: Int?) -> Int {
        guard let coin else { return 0 }
        return [1, 3, 3, 1, 0, 0, 0, 0][min(max(coin, 0), coinFrames - 1)]
    }

    private mutating func drawCoin(_ frame: Int?, x: Int) {
        guard let frame, (0..<Self.coinFrames).contains(frame) else { return }
        let faces = [[".YY.", "YWYY", "YYYY", ".YY."], [".YY.", ".YY.", ".YY.", ".YY."]]
        draw(PixelArt(rows: faces[frame % 2]), x: x, bottom: Self.ground - ToolCharacter.height - 1 - min(frame, 4))
    }

    /// Two z's that rise and fade out of the way.
    private mutating func drawSnore(x: Int, tick: Int) {
        let step = wrap(tick, 8)
        let letter = PixelArt(rows: ["GGGG", "..G.", ".G..", "GGGG"])
        draw(letter, x: x + step / 4, bottom: Self.ground - 8 - step / 2)
        if step > 1 { draw(letter, x: x + 6 + step / 4, bottom: Self.ground - 11 - step / 3) }
    }

    // MARK: Props

    private static func propWidth(_ provider: String) -> Int {
        switch provider {
        case "claude", "codex": 7
        default: 0
        }
    }

    private mutating func drawProp(_ provider: String, x: Int, tick: Int) {
        switch provider {
        case "claude": drawPot(x: x, tick: tick)
        case "codex": drawTerminal(x: x, tick: tick)
        case "antigravity": drawBeam(x: x - ToolCharacter.width, tick: tick)
        case "gemini": drawBalls(x: x - ToolCharacter.width, tick: tick)
        case "copilot": drawPlane(x: x - ToolCharacter.width, tick: tick)
        default: break
        }
    }

    /// Something brews: a stirring spoon, steam, a flickering fire.
    private mutating func drawPot(x: Int, tick: Int) {
        let flame = tick.isMultiple(of: 2) ? ".R.Y.R." : ".Y.R.Y."
        draw(PixelArt(rows: ["GGGGGGG", ".DYYYD.", ".DDDDD.", ".DDDDD.", "..DDD..", flame]), x: x, bottom: Self.ground - 1)
        let spoon = [2, 3, 4, 3][wrap(tick / 2, 4)]
        for y in 1...3 { put(x + spoon, Self.ground - 6 - y, 0xF2EEE6) }
        for puff in 0..<3 {
            let rise = wrap(tick + puff * 3, 9)
            put(x + 1 + puff * 2 + rise % 2, Self.ground - 9 - rise, rise > 5 ? 0x55585D : 0x8E9196)
        }
    }

    /// Lines of code run up a screen.
    private mutating func drawTerminal(x: Int, tick: Int) {
        let frame = Array(repeating: "GKKKKKG", count: 6)
        draw(PixelArt(rows: ["GGGGGGG"] + frame + ["GGGGGGG", "..DDD..", ".DDDDD."]), x: x, bottom: Self.ground - 1)
        let lengths = [4, 3, 5, 2, 4, 5, 1, 3]
        for row in 0..<3 {
            let line = tick / 6 + row
            let indent = line % 3 == 1 ? 1 : 0
            // The last line is still being typed.
            let length = row == 2 ? min(wrap(tick, 6) + 1, lengths[line % 8]) : lengths[line % 8]
            for k in 0..<min(length, 5 - indent) {
                put(x + 1 + indent + k, Self.ground - 9 + row * 2, [0x8FE3B4, 0x9AA8F5, 0xDCB364][line % 3])
            }
        }
    }

    /// A block floats up the saucer's beam.
    private mutating func drawBeam(x: Int, tick: Int) {
        for y in (Self.ground - 4)..<Self.ground {
            for dx in 4...9 where (dx + y + tick).isMultiple(of: 3) { put(x + dx, y, 0x4F9676) }
        }
        let y = Self.ground - 1 - wrap(tick / 2, 4)
        for (dx, dy) in [(6, 0), (7, 0), (6, -1), (7, -1)] { put(x + dx, y + dy, 0xDCB364) }
    }

    /// Three balls on one arc over the ears.
    private mutating func drawBalls(x: Int, tick: Int) {
        let arc = [(0, 13), (1, 15), (4, 17), (7, 17), (10, 17), (12, 15), (13, 13), (10, 14), (6, 14), (3, 14)]
        for (ball, rgb) in [UInt32(0xDCB364), 0x9AA8F5, 0x86CEAB].enumerated() {
            let (dx, up) = arc[wrap(tick + ball * 3, arc.count)]
            put(x + dx, Self.ground - up, rgb)
            put(x + dx + 1, Self.ground - up, rgb)
        }
    }

    /// A paper plane crosses over the penguin.
    private mutating func drawPlane(x: Int, tick: Int) {
        let at = wrap(tick, 28)
        let bob = [0, 0, 1, 1, 2, 1, 1][at / 4]
        draw(PixelArt(rows: ["W....", "WWWW.", "WGWWW", ".G..."]), x: x - 6 + at, bottom: Self.ground - 13 - bob)
    }
}
