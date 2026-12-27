/// One frame of the dot-matrix stage: whoever is at work and what they do, or the last one asleep.
struct Stage {
    static let cols = 46
    static let rows = 27
    /// The ground's row; the dots below it are left for the numbers.
    static let ground = 20
    /// The most characters that share the stage.
    static let most = 3
    /// Frames a coin takes to rise and go.
    static let coinFrames = 8

    /// The ink of every dot, row by row; nil is unlit.
    private(set) var dots: [UInt32?] = Array(repeating: nil, count: cols * rows)

    subscript(x: Int, y: Int) -> UInt32? { dots[y * Self.cols + x] }

    /// `cast` holds the tools at work, in the tools' order. With none, `resting` sleeps. `coin` is
    /// the frame of the coin that a finished turn or a click tosses up.
    init(cast: [String], resting: String, tick: Int, coin: Int? = nil) {
        drawStars(tick)
        drawGround(moving: !cast.isEmpty, tick: tick)
        let players = cast.prefix(Self.most)
        let slot = Self.cols / max(players.count, 1)
        for (i, provider) in players.enumerated() {
            let props = players.count < Self.most
            let span = ToolCharacter.width + (props ? Self.propWidth(provider) : 0)
            let left = i * slot + (slot - span) / 2
            let character = ToolCharacter.of(provider)
            let jump = i == 0 ? Self.jump(coin) : 0
            // Neighbours are out of step, so the stage does not beat as one.
            let step = tick / 2 + i
            if props { drawProp(provider, x: left + ToolCharacter.width, tick: tick) }
            draw(character.working(step), character.inks, x: left, bottom: Self.ground - 1 - character.lift(step) - jump)
            if i == 0 { drawCoin(coin, x: left + ToolCharacter.width / 2 - 1) }
        }
        if players.isEmpty {
            let character = ToolCharacter.of(resting), left = (Self.cols - ToolCharacter.width) / 2
            let jump = Self.jump(coin)
            draw(jump > 0 ? character.working(1) : character.asleep, character.inks, x: left, bottom: Self.ground - 1 - jump)
            if coin == nil { drawSnore(x: left + ToolCharacter.width, tick: tick) }
            drawCoin(coin, x: left + ToolCharacter.width / 2 - 1)
        }
    }

    private mutating func put(_ x: Int, _ y: Int, _ rgb: UInt32) {
        guard x >= 0, y >= 0, x < Self.cols, y <= Self.ground else { return }
        dots[y * Self.cols + x] = rgb
    }

    private mutating func draw(_ art: PixelArt, _ inks: [Character: UInt32] = PixelArt.inks, x: Int, bottom: Int) {
        let top = bottom - art.height + 1
        art.eachDot(inks: inks) { put(x + $0, top + $1, $2) }
    }

    private mutating func drawStars(_ tick: Int) {
        for s in 0..<11 where wrap(tick / 3 + s * 3, 11) != 0 {
            put(wrap(s * 17 + 5, Self.cols), 3 + wrap(s * 7, Self.ground - 8), s.isMultiple(of: 3) ? 0x5E6166 : 0x3F4145)
        }
    }

    /// Paving that runs past while someone works.
    private mutating func drawGround(moving: Bool, tick: Int) {
        for x in 0..<Self.cols {
            put(x, Self.ground, wrap(x + (moving ? tick : 0), 8) == 0 ? 0x3A3C40 : 0x6A6D72)
        }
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
