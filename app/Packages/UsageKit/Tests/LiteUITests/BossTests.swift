import AppKit
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// The week's boss: its size, its end and the raids.
@MainActor
struct BossTests {
    private static let million = 1_000_000

    /// 2026-11-30 is a Monday.
    private static func boss(_ days: [String: [String: Int]], at: String) throws -> WeekBoss {
        let s = try ArenaScoreTests.snapshot(days, at: at)
        return WeekBoss(snapshot: s, at: s.generatedAt, calendar: ArenaScoreTests.istanbul)
    }

    @Test func itsSizeIsAnAverageWeek() throws {
        let days = ["2026-11-10": ["claude": 60 * Self.million], "2026-11-24": ["claude": 20 * Self.million, "codex": 20 * Self.million],
                    "2026-11-30": ["codex": 10 * Self.million], "2026-12-02": ["claude": 15 * Self.million]]
        // The week between them had no use and does not count.
        let now = try Self.boss(days, at: "2026-12-02T10:00:00+03:00")
        #expect(now.week == "2026-11-30" && now.goal == 50_000_000 && now.dealt == 25_000_000 && now.health == 0.5 && !now.isBeaten)
        let next = try Self.boss(days, at: "2026-12-07T10:00:00+03:00")
        #expect(next.week == "2026-12-07" && next.kind != now.kind && next.dealt == 0 && next.percent == 100)
        // Without a past there is a first goal, and a quiet past makes no dwarf of it.
        #expect(try Self.boss([:], at: "2026-12-02T10:00:00+03:00").goal == 50_000_000)
        #expect(try Self.boss(["2026-11-24": ["claude": 5]], at: "2026-12-02T10:00:00+03:00").goal == 20_000_000)
    }

    @Test func itFallsOnceAWeekAndNotOnTheFirstLook() throws {
        let name = "burnrate-boss-tests", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.removePersistentDomain(forName: name)
        func falls(_ store: LiteStore, _ at: String, _ tokens: Int) throws -> Int {
            store.handle(.snapshot(try ArenaScoreTests.snapshot([String(at.prefix(10)): ["claude": tokens * Self.million]], at: at)))
            return store.takeCalls().count { $0 == .bossDown }
        }
        let store = LiteStore(defaults: defaults)
        #expect(try falls(store, "2026-12-01T10:00:00Z", 60) == 0)
        #expect(try falls(store, "2026-12-08T10:00:00Z", 10) == 0)
        #expect(try falls(store, "2026-12-08T11:00:00Z", 60) == 1)
        #expect(try falls(store, "2026-12-08T12:00:00Z", 70) == 0)
        #expect(try falls(LiteStore(defaults: defaults), "2026-12-08T13:00:00Z", 80) == 0)
    }

    private static func fight(_ seed: UInt64, awake: Bool = true, dealt: Int64 = 40) -> Fight {
        let fight = Fight(seed: seed)
        fight.update(corners: Standings.corners.map { Corner(tool: $0, isAwake: awake, agents: 1) }, leader: 0, lava: 0,
                     boss: WeekBoss(week: "w", kind: .golem, goal: 100, dealt: dealt))
        return fight
    }

    @Test(arguments: 1...4) func aRaidStartsAndEndsWithoutHarm(seed: UInt64) {
        let fight = Self.fight(seed)
        var raids = 0, hits = 0, was = false
        for _ in 0..<(60 * 25) {
            fight.step(40)
            if fight.raid != nil, !was { raids += 1 }
            was = fight.raid != nil
            if let r = fight.raid, r.hurtAt == fight.time { hits += 1 }
            #expect(fight.ultra == nil && fight.numbers.isEmpty)
            #expect(fight.fighters.allSatisfy { $0.x >= 0.9 && $0.x <= Fight.width - 14.9 && $0.y >= 0 && $0.y <= 68 && $0.health == 100 })
        }
        #expect(raids == 1 && hits > 20 && fight.raid == nil && fight.isBossUp)
    }

    @Test func theTokensOfARaidLandOnTheBoss() {
        let fight = Self.fight(3)
        while fight.raid == nil { fight.step(40) }
        fight.blow(team: 0, tokens: 3_000_000)
        var texts = Set<String>()
        for _ in 0..<(18 * 25) {
            fight.step(40)
            fight.numbers.forEach { texts.insert($0.text) }
        }
        #expect(texts == ["1.5M"] || texts == ["1,5M"])
        #expect(fight.fighters.allSatisfy { $0.owed == 0 && $0.health == 100 })
    }

    @Test func aBeatenBossFallsEvenBeforeSleepersAndStaysGone() {
        let fight = Self.fight(5, awake: false, dealt: 100)
        #expect(!fight.isBossUp)
        for _ in 0..<(20 * 25) { fight.step(40) }
        #expect(fight.raid == nil && !fight.isBusy)
        fight.slay()
        #expect(fight.isBossUp && fight.isBusy)
        var shouts: [Fight.Shout] = []
        for _ in 0..<(25 * 25) {
            fight.step(40)
            if let shout = fight.cry?.shout, shouts.last != shout { shouts.append(shout) }
        }
        #expect(shouts == [.lastStand, .together, .bossDown])
        #expect(!fight.isBossUp && fight.raid == nil && !fight.isBusy)
    }

    @Test func nobodyRaidsWhileAllSleep() {
        let fight = Self.fight(6, awake: false)
        for _ in 0..<(30 * 25) { fight.step(40) }
        #expect(fight.raid == nil && !fight.isBusy && fight.isBossUp)
    }

    /// All three at rest and at the turns of a raid: `BURNRATE_BOSS_DIR=/tmp/boss`.
    @Test func rendersBoss() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_BOSS_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let looks: [(WeekBoss.Kind, ArenaPlace)] = [(.golem, ArenaPlace(ground: .volcano, light: .moon)),
                                                    (.giant, ArenaPlace(ground: .ice, light: .sun)),
                                                    (.robot, ArenaPlace(ground: .space, light: .moon))]
        var frames: [[CGImage]] = []
        for (kind, place) in looks {
            let fight = Fight(seed: 4, isShow: true), picture = ArenaPicture(place: place)
            let boss = WeekBoss(week: "w", kind: kind, goal: 100, dealt: 38)
            fight.update(corners: Standings.corners.map { Corner(tool: $0, isAwake: true, agents: $0 == "claude" ? 1 : 0, level: 20) },
                         leader: 0, lava: 0, boss: boss)
            var row: [CGImage] = []
            func shoot() throws { try row.append(#require(picture.frame(of: fight).image())) }
            func play(until done: () -> Bool) { for _ in 0..<1500 where !done() { fight.step(40) } }
            for _ in 0..<25 { fight.step(40) }
            try shoot()
            play { fight.raid != nil && fight.time - (fight.raid?.start ?? 0) > 700 }
            try shoot()
            play { fight.fighters.contains { ($0.assault?.count ?? 0) > 1 } }
            try shoot()
            play { fight.raid?.blow.map { !$0.isStamp && fight.time - $0.start > 800 } ?? false }
            try shoot()
            play { fight.raid.map { fight.time - $0.gather > 1500 } ?? true }
            try shoot()
            fight.slay()
            play { fight.raid.map { $0.isLast && fight.time - $0.gather > Fight.raidImpact + 1300 } ?? false }
            try shoot()
            frames.append(row)
        }
        let sheet = Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<6, id: \.self) { col in
                GridRow {
                    ForEach(0..<3, id: \.self) { kind in
                        Image(decorative: frames[kind][col], scale: 1).interpolation(.none).resizable().frame(width: 369, height: 225)
                    }
                }
            }
        }
        let image = try #require(ImageRenderer(content: sheet).cgImage)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: "\(dir)/boss.png"))
    }
}
