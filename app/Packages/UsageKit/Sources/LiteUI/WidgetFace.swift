import SwiftUI
import UsageCore

/// The widget's face: the score with the limits, small as a list and wide as the arena.
public struct WidgetFace: View {
    /// Nil before the app has written anything.
    let brief: WidgetBrief?
    let date: Date
    let isWide: Bool

    public init(brief: WidgetBrief?, date: Date, isWide: Bool) {
        self.brief = brief
        self.date = date
        self.isWide = isWide
    }

    public var body: some View {
        Group {
            if let brief {
                if isWide { WideFace(brief: brief, date: date) } else { SmallFace(brief: brief) }
            } else {
                VStack(spacing: 10) {
                    PixelArtView(art: .mark, pixel: 6, gap: 1.2)
                    Text(L("Open Burnrate Lite to see the score here.")).font(.system(size: 12)).foregroundStyle(Ink.second)
                        .multilineTextAlignment(.center)
                }
                .padding(16)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tinted(brief.flatMap { ScreenTint(rawValue: $0.screen) } ?? .color)
        .environment(\.colorScheme, .dark)
    }

    public static let background = Ink.well
}

private struct SmallFace: View {
    let brief: WidgetBrief

    var body: some View {
        VStack(spacing: 0) {
            ForEach(brief.sides, id: \.tool) { side in
                let character = ToolCharacter.of(side.tool), points = String(side.points)
                HStack(spacing: 8) {
                    PixelArtView(art: side.isAwake ? character.working(1) : character.asleep, inks: character.inks(side.coat), pixel: 2)
                    PixelText(text: points, pixel: PixelText.fit(points, sizes: [2.6, 2, 1.6], width: 50),
                              color: side.tool == brief.leader ? Ink.sun : Ink.text)
                    Spacer(minLength: 0)
                    LimitReadout(limit: side.limit)
                }
                .frame(maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(LiteTools.name(side.tool)): " + L("\(points) points") + ", " + side.limit.spoken))
            }
            Rule()
            HStack {
                PixelText(text: brief.total, pixel: PixelText.fit(brief.total, sizes: [2.2, 1.8, 1.5], width: 100))
                Spacer(minLength: 0)
                Text(brief.isSample ? L("Sample") : L("Today")).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Ink.second)
            }
            .padding(.top, 9)
        }
        .padding(14)
    }
}

private struct WideFace: View {
    let brief: WidgetBrief
    let date: Date

    var body: some View {
        VStack(spacing: 0) {
            ScoreStrip(standings: Standings(fighters: brief.sides.map(\.tool), points: brief.sides.map(\.points), leader: brief.leader),
                       limits: brief.sides.map(\.limit))
            Color.clear.overlay(alignment: .bottom) {
                if let scene { Image(decorative: scene, scale: 1).interpolation(.none).resizable().scaledToFill().offset(y: 7) }
            }
            .clipped()
            .overlay(alignment: .topLeading) {
                PixelText(text: brief.total, pixel: 2).padding(6).background(Ink.well.opacity(0.75)).padding(6)
            }
            .overlay(alignment: .topTrailing) {
                if brief.isSample { Text(L("Sample")).engraved().padding(6).background(Ink.well.opacity(0.75)).padding(6) }
            }
        }
        .frame(width: ArenaView.size.width)
    }

    /// A posed moment of the fight, another one at each turn: the widget shows the arena's lower
    /// half, and everyone stands in it.
    private var scene: CGImage? {
        let fight = Fight(seed: UInt64(max(date.timeIntervalSince1970, 0) / 60))
        fight.update(corners: brief.sides.map { Corner(tool: $0.tool, isAwake: $0.isAwake, level: $0.level, coat: $0.coat) },
                     leader: brief.sides.firstIndex { $0.tool == brief.leader }, lava: 0)
        for _ in 0..<5 { fight.step(40) }
        fight.pose()
        return ArenaPicture(place: ArenaPlace(at: date)).frame(of: fight).image()
    }
}

private extension Fight {
    /// Everyone awake goes for the next one over, in the air and on the ground.
    func pose() {
        let acts: [Act] = [.kick, .uppercut, .cross, .jab].shuffled(using: &dice)
        for (i, b) in fighters.filter({ corners[$0.team].isAwake }).enumerated() {
            guard let foe = foes(of: b).min(by: { ($0.distance(to: b), $0.team) < ($1.distance(to: b), $1.team) }) else { continue }
            b.face = foe.x >= b.x ? 1 : -1
            b.x += b.face * 9
            b.y = i.isMultiple(of: 2) ? 0 : 9
            swing(b, acts[i % acts.count])
            burst(b.center.x + b.face * 12, b.y + 6, 9, color(b.team), 14)
        }
        for _ in 0..<2 { step(30) }
    }
}

private extension WidgetBrief.Side {
    var limit: LiteBoard.ToolLimit {
        LiteBoard.ToolLimit(id: tool, windows: limits.map {
            LimitCard(provider: tool, window: $0.window, label: $0.label, usedPercent: $0.used, resetsAt: $0.resetsAt,
                      source: $0.isEstimate ? .estimate : .measured, pace: nil, plan: nil)
        })
    }
}

/// The widget's name and description in the gallery.
public enum WidgetWords {
    public static var name: String { L("Token fight") }
    public static var description: String { L("Today's score and the limits of your AI coding tools.") }
}
