import Foundation

/// News from outside the fight: a level reached, a badge earned.
extension Fight {
    private static let mostNews = 4

    /// Shows a band as soon as nothing else is on.
    func announce(_ shout: Shout, team: Int = 0) {
        if news.count < Self.mostNews { news.append(Cry(shout: shout, team: team, start: 0)) }
    }

    func stepNews() {
        guard cry == nil, ultra == nil, party == nil, handover == nil, raid == nil, !isBossDue, !news.isEmpty else { return }
        let next = news.removeFirst()
        cry = Cry(shout: next.shout, team: next.team, start: clock)
        if case .level = next.shout { promote(next.team) } else { gleam() }
    }

    /// The tool that rose stands in a column of light for a moment.
    private func promote(_ team: Int) {
        guard let b = head(team), !b.isDown else { return }
        b.gesture = (.cheer, time + 1100)
        burst(b.center.x, b.center.y, 24, 0xDCB364, 34)
        burst(b.center.x, b.center.y, 14, color(team), 20)
        for i in 0..<34 {
            spark(b.center.x + dice.roll(-9, 9), b.y + dice.roll(0, 6), dice.roll(-6, 6), dice.roll(30, 95),
                  i.isMultiple(of: 3) ? 0xFFF3D0 : 0xDCB364, dice.roll(600, 1300))
        }
        flashAt = clock
        jolt(3)
    }

    /// Gold rains from the band.
    private func gleam() {
        for i in 0..<44 {
            spark(dice.roll(6, Self.width - 6), dice.roll(48, 56), dice.roll(-8, 8), dice.roll(-10, 14),
                  i.isMultiple(of: 3) ? 0xFFF3D0 : 0xDCB364, dice.roll(700, 1500), 45)
        }
    }
}
