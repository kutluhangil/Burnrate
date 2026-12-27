/// Who plays a tool on the stage and in the menu bar. The characters are Burnrate Lite's own: the
/// tools' mascots and logos belong to their makers.
struct ToolCharacter: Sendable {
    /// Its colour and the colour's shade.
    let color: UInt32
    let shade: UInt32
    /// Two steps of the same work.
    private let steps: [PixelArt]
    /// Rows its feet are off the ground, step by step.
    let lifts: [Int]

    static let width = 14
    static let height = 12

    var inks: [Character: UInt32] {
        PixelArt.inks.merging(["A": color, "B": shade]) { $1 }
    }

    /// At work: the steps in turn, with a blink now and then.
    func working(_ tick: Int) -> PixelArt {
        let art = steps[wrap(tick, steps.count)]
        return wrap(tick, 19) == 0 ? Self.shut(art) : art
    }

    func lift(_ tick: Int) -> Int { lifts[wrap(tick, lifts.count)] }

    /// Asleep: eyes shut and sunk by a row.
    var asleep: PixelArt {
        PixelArt(rows: [String(repeating: ".", count: Self.width)] + Self.shut(steps[0]).rows.dropLast())
    }

    /// Eyes are the letter E, black until shut, or V on a dark visor, lit until shut.
    private static func shut(_ art: PixelArt) -> PixelArt {
        PixelArt(rows: art.rows.map { $0.replacing("E", with: "B").replacing("V", with: "D") })
    }

    private init(color: UInt32, shade: UInt32, lifts: [Int] = [0], _ steps: [String]...) {
        self.color = color
        self.shade = shade
        self.lifts = lifts
        self.steps = steps.map(PixelArt.init)
    }

    static func of(_ provider: String) -> ToolCharacter {
        switch provider {
        case "codex": robot
        case "antigravity": saucer
        case "gemini": rabbit
        case "copilot": penguin
        default: fox
        }
    }

    /// Claude Code: a fox at the pot.
    private static let fox = ToolCharacter(color: 0xE8915A, shade: 0xB2633A, [
        ".......A....A.",
        ".......AA..AA.",
        "WW.....AAAAAA.",
        "WAA....AEAAEA.",
        ".AAA...AAAAAA.",
        ".AAA...WWKKWW.",
        "..AA..AAWWWW..",
        "...AAAAAAAAAA.",
        "...AAAAWWA..AA",
        "...AAAAWWA....",
        "...AA.AA.AA...",
        "...BB.BB.BB...",
    ], [
        ".......A....A.",
        ".......AA..AA.",
        ".WW....AAAAAA.",
        ".AAW...AEAAEA.",
        ".AAA...AAAAAA.",
        "..AA...WWKKWW.",
        "..AA..AAWWWW..",
        "...AAAAAAAAAAA",
        "...AAAAWWA..A.",
        "...AAAAWWA....",
        "...AA.AA.AA...",
        "..BB..BB..BB..",
    ])

    /// Codex: a robot at a terminal.
    private static let robot = ToolCharacter(color: 0x9AA8F5, shade: 0x6773C4, [
        "......Y.......",
        "......B.......",
        "..AAAAAAAAA...",
        "..AKKKKKKKA...",
        "..AKVKKKVKA...",
        "..AKKKKKKKA...",
        "..AAAAAAAAA...",
        "....BBBBB.....",
        ".AAAAAAAAAAAA.",
        ".A.AAYAYAA..A.",
        "...AAAAAAA....",
        "...BB...BB....",
    ], [
        "......R.......",
        "......B.......",
        "..AAAAAAAAA...",
        "..AKKKKKKKA...",
        "..AKKVKKKVA...",
        "..AKKKKKKKA...",
        "..AAAAAAAAA...",
        "....BBBBB.....",
        ".AAAAAAAAAAA..",
        ".A.AAYAYAA.AA.",
        "...AAAAAAA....",
        "...BB...BB....",
    ])

    /// Antigravity: a saucer that floats.
    private static let saucer = ToolCharacter(color: 0x86CEAB, shade: 0x4F9676, lifts: [2, 2, 3, 3, 4, 4, 3, 3], [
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
        "....Y....Y....",
        "..............",
    ], [
        "....GGGGGG....",
        "...G......G...",
        "..G..AAAA..G..",
        "..G.AEAAEA.G..",
        "..G.AAAAAA.G..",
        "..GGGAAAAGGG..",
        ".AAAAAAAAAAAA.",
        "AABAAYAAYAABAA",
        ".AAAAAAAAAAAA.",
        "...BBBBBBBB...",
        "...Y......Y...",
        "..............",
    ])

    /// Gemini CLI: a rabbit that juggles.
    private static let rabbit = ToolCharacter(color: 0xE69BA8, shade: 0xB06675, [
        "...AA....AA...",
        "...AW....WA...",
        "...AW....WA...",
        "...AAAAAAAA...",
        "...AEAAAAEA...",
        "...AAAWWAAA...",
        "A...AAAAAA...A",
        "AA.AAAAAAAA.AA",
        ".AAAAWWWWAAAA.",
        "...AAWWWWAA...",
        "...AAAAAAAA...",
        "...BB....BB...",
    ], [
        "..AA......AA..",
        "..AWA....AWA..",
        "...AW....WA...",
        "...AAAAAAAA...",
        "...AEAAAAEA...",
        "...AAAWWAAA...",
        "....AAAAAA....",
        "...AAAAAAAA...",
        "AAAAAWWWWAAAAA",
        "...AAWWWWAA...",
        "...AAAAAAAA...",
        "..BB......BB..",
    ])

    /// Copilot CLI: a penguin with goggles that throws paper planes.
    private static let penguin = ToolCharacter(color: 0x8E97A6, shade: 0x5D6675, [
        "....AAAAAA....",
        "...AAAAAAAA...",
        "..YYYYAAYYYY..",
        "..YWEYYYYWEY..",
        "..YYYYOOYYYY..",
        "...AAAOOAAA...",
        "..AAWWWWWWAA..",
        ".AAAWWWWWWAAA.",
        ".A.AWWWWWWA.A.",
        "...AWWWWWWA...",
        "...AAWWWWAA...",
        "...OOO..OOO...",
    ], [
        "....AAAAAA....",
        "...AAAAAAAA...",
        "..YYYYAAYYYY..",
        "..YWEYYYYWEY..",
        "..YYYYOOYYYY..",
        "...AAAOOAAA.A.",
        "..AAWWWWWWAAA.",
        ".AAAWWWWWWAA..",
        ".A.AWWWWWWA...",
        "...AWWWWWWA...",
        "...AAWWWWAA...",
        "...OOO..OOO...",
    ])
}

/// The remainder that is never negative.
func wrap(_ v: Int, _ n: Int) -> Int { ((v % n) + n) % n }
