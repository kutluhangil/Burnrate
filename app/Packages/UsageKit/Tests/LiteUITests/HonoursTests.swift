import AppKit
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// Levels, belts, coats and badges.
@MainActor
struct HonoursTests {
    private static func honours(_ days: [String: [String: Int]], marks: [DayMarks] = []) throws -> Honours {
        let s = try ArenaScoreTests.snapshot(days, at: "2026-12-10T10:00:00+03:00")
        return Honours(snapshot: s, marks: marks, calendar: ArenaScoreTests.istanbul)
    }

    @Test func levelsTakeLongerAndLonger() {
        #expect(Level.of(0) == 1 && Level.of(1_999_999) == 1 && Level.of(2_000_000) == 2 && Level.of(.max) == 99)
        for level in 1...Level.highest { #expect(Level.of(Level.tokens(for: level)) == level) }
        #expect(Level.progress(5_000_000) == 0.5 && Level.progress(.max) == 1)
        #expect(Rank.of(4) == nil && Rank.of(5) == .yellow && Rank.of(39) == .purple && Rank.of(99) == .black)
    }

    @Test func badgesComeFromTheDays() throws {
        // Four days in a row, the third won by another tool, and today is not over.
        let some = try Self.honours(["2026-12-06": ["claude": 12_000_000], "2026-12-07": ["claude": 5], "2026-12-08": ["codex": 5],
                                     "2026-12-09": ["claude": 5], "2026-12-10": ["claude": 5, "codex": 1, "antigravity": 1]])
        #expect(some.badges.filter { $0 != .billion } == [.firstWin, .warmUp, .fullHouse])
        let run = Dictionary(uniqueKeysWithValues: (3...9).map { ("2026-12-0\($0)", ["claude": 5]) })
        let marks = [DayMarks(day: "", hardest: .init(tool: "claude", value: 1_000_000), combo: .init(tool: "claude", value: 25))]
        #expect(try Self.honours(run, marks: marks).badges.filter { $0 != .billion }
            == [.firstWin, .week, .hatTrick, .heavyHand, .unstoppable])
        // A day off breaks the run.
        #expect(try !Self.honours(run.filter { $0.key != "2026-12-06" }).badges.contains(.week))
    }

    @Test func onlyWhatIsNewIsNewsAndNothingIsTakenBack() throws {
        var kept = Honours()
        let first = try Self.honours(["2026-12-09": ["claude": 5]])
        #expect(kept.take(first).isEmpty && kept == first && kept.take(first).isEmpty)
        let more = try Self.honours(["2026-12-08": ["claude": 5], "2026-12-09": ["claude": 11_000_000]])
        #expect(kept.take(more) == [.badge(.warmUp)])
        #expect(kept.take(first).isEmpty && kept.badges.contains(.warmUp))
        #expect(try JSONDecoder().decode(Honours.self, from: JSONEncoder().encode(kept)) == kept)
    }

    @Test func newsWaitsForItsTurnAndEnds() {
        let fight = Fight(seed: 2)
        fight.update(corners: Standings.corners.map { Corner(tool: $0) }, leader: nil, lava: 0)
        fight.announce(.level("Claude", 7), team: 0)
        fight.announce(.badge(.week))
        fight.step(40)
        #expect(fight.cry?.shout == .level("Claude", 7) && fight.isBusy)
        for _ in 0..<60 { fight.step(40) }
        #expect(fight.cry?.shout == .badge(.week))
        for _ in 0..<150 { fight.step(40) }
        #expect(fight.cry == nil && !fight.isBusy && fight.fighters.allSatisfy { $0.health == 100 })
    }

    @Test func everyBadgeHasAPictureOfItsOwn() {
        for badge in Badge.allCases { #expect(badge.art.height == 11 && badge.art.rows.allSatisfy { $0.count == 11 }, "\(badge)") }
        #expect(Set(Badge.allCases.map { $0.art.rows.joined() }).count == Badge.allCases.count)
    }

    /// The window, and the belts and coats in the arena: `BURNRATE_HONOURS_DIR=/tmp/honours`, with BURNRATE_MEDIA_LANG.
    @Test func rendersHonours() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_HONOURS_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        if lang != "en" { localizationOverride = Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) }
        defer { localizationOverride = nil }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func save(_ view: some View, _ name: String) throws {
            let renderer = ImageRenderer(content: view.environment(\.locale, Locale(identifier: lang)))
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        let store = LiteStore(), name = "burnrate-honours-renders"
        store.rehearse(SampleData.events())
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = LitePreferences(defaults: defaults)
        prefs.coats = ["codex": "silver"]
        try save(HonoursView(store: store, prefs: prefs), "\(lang)-window")

        var frames: [CGImage] = []
        for (i, looks) in [[(68, Coat.own), (12, .own), (38, .own)], [(26, .gold), (22, .silver), (99, .prism)]].enumerated() {
            let fight = Fight(seed: 5, isShow: true)
            fight.update(corners: zip(Standings.corners, looks).map { Corner(tool: $0, isAwake: true, level: $1.0, coat: $1.1) },
                         leader: nil, lava: 0)
            fight.announce(.level("Claude", 68), team: 0)
            let picture = ArenaPicture(place: ArenaPlace(ground: i == 0 ? .ice : .space, light: .moon))
            for _ in 0..<3 {
                for _ in 0..<13 { fight.step(40) }
                try frames.append(#require(picture.frame(of: fight).image()))
            }
        }
        try save(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { col in
                        Image(decorative: frames[row * 3 + col], scale: 1).interpolation(.none).resizable().frame(width: 369, height: 225)
                    }
                }
            }
        }, "arena")
    }
}
