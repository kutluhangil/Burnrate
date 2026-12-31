import Foundation
import Testing
@testable import LiteUI

/// The fight must stay under WCAG 2.3.1's limit: no more than three flashes a second over a quarter
/// of the screen. The arena is about as large as the field that the rule looks at.
struct FlickerTests {
    /// Counts, for every dot, how often its light turned by a tenth and back.
    private struct Meter {
        private static let light: [Double] = (0...255).map {
            let c = Double($0) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        private var turn = [Double](repeating: -1, count: Raster.columns * Raster.rows)
        private var isRising = [Bool](repeating: false, count: Raster.columns * Raster.rows)
        private var turns = [[Double]](repeating: [], count: Raster.columns * Raster.rows)

        /// The share of the dots that flashed more than three times in the last second.
        mutating func add(_ raster: Raster, at time: Double) -> Double {
            var over = 0
            for (i, c) in raster.dots.enumerated() {
                let red = Self.light[Int(c >> 16 & 0xFF)], green = Self.light[Int(c >> 8 & 0xFF)], blue = Self.light[Int(c & 0xFF)]
                let now = 0.2126 * red + 0.7152 * green + 0.0722 * blue
                if turn[i] < 0 { turn[i] = now }
                if isRising[i] == (now > turn[i]) {
                    turn[i] = now // still going the same way
                } else if abs(now - turn[i]) >= 0.1, min(now, turn[i]) < 0.8 {
                    isRising[i].toggle()
                    turn[i] = now
                    turns[i].append(time)
                }
                while let first = turns[i].first, time - first >= 1000 { turns[i].removeFirst() }
                if turns[i].count > 6 { over += 1 } // a flash is a pair of turns
            }
            return Double(over) / Double(turns.count)
        }
    }

    /// Seeds in which every hit on the boss once lit it up, 27 % of the screen many times a second.
    @Test(arguments: [4, 6, 7] as [UInt64]) func theFightDoesNotFlash(seed: UInt64) {
        let fight = Fight(seed: seed), picture = ArenaPicture(place: ArenaPlace(ground: .volcano, light: .moon))
        fight.update(corners: Standings.corners.map { Corner(tool: $0, isAwake: true, agents: 2) }, leader: 0, lava: 0.5,
                     boss: WeekBoss(week: "w", kind: .golem, goal: 100, dealt: 40))
        var meter = Meter(), worst = 0.0
        for i in 0..<(22 * 25) {
            if i.isMultiple(of: 40) { fight.blow(team: i / 40 % 3, tokens: 3_000_000) }
            fight.step(40)
            worst = max(worst, meter.add(picture.frame(of: fight), at: Double(i) * 40))
        }
        #expect(worst < 0.25, "\(Int(worst * 100))% of the dots flashed")
    }
}
