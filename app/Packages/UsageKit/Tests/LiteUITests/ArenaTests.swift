import Foundation
import Testing
@testable import LiteUI
@testable import UsageCore

/// The score, the referee and the ceremony.
@MainActor
struct ArenaScoreTests {
    nonisolated static let istanbul: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? .gmt
        return c
    }()

    /// A snapshot with tokens by day and tool, through the real decoder.
    static func snapshot(_ days: [String: [String: Int]], at: String, session: Double? = nil, state: String = "ready",
                         limits: [[String: Any]]? = nil) throws -> Snapshot {
        let fixture = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../../core/testdata/snapshot-v1.json")
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        json["generated_at"] = at
        json["scan"] = ["state": state, "progress": 1]
        json["daily"] = days.sorted { $0.key < $1.key }.map { day, tools in
            ["date": day, "providers": tools.mapValues { ["tokens": $0, "cost": 0, "active_s": 0] }] as [String: Any]
        }
        let windows = session.map { used in
            [["id": "session", "label": "5 hours", "minutes": 300, "used_percent": used, "confidence": "measured",
              "resets_at": "2027-01-01T00:00:00+03:00"] as [String: Any]]
        }
        json["limits"] = limits ?? windows.map {
            [["id": "claude", "source": "statusline", "observed_at": at, "windows": $0] as [String: Any]]
        } ?? []
        guard case .snapshot(let s)? = CoreEvent.decode(try JSONSerialization.data(withJSONObject: json)) else {
            throw CocoaError(.coderReadCorrupt)
        }
        return s
    }

    @Test func pointsAreTodaysTokensAndLongerPeriodsCountDays() throws {
        // 2026-12-03 is a Thursday.
        let s = try Self.snapshot(["2026-12-01": ["claude": 9_000_000], "2026-12-02": ["codex": 5_000_000, "claude": 1],
                                   "2026-12-03": ["claude": 1_250_000, "codex": 1_100_000]], at: "2026-12-03T10:00:00+03:00")
        let today = Standings(snapshot: s, fighters: Standings.corners, at: s.generatedAt, calendar: Self.istanbul)
        #expect(today.points == [12, 11, 0] && today.leader == "claude" && today.isClose)
        #expect(today.week.map(\.tool) == [nil, nil, nil, nil, nil, "claude", "codex"] && today.champion == "codex")
        let all = Standings(snapshot: s, fighters: Standings.corners, period: "all", at: s.generatedAt, calendar: Self.istanbul)
        #expect(all.points == [1, 1, 0])
    }

    @Test func theBeltGoesByTheLastFullWeek() throws {
        let days = ["2026-11-23": ["codex": 3], "2026-11-24": ["codex": 3], "2026-11-29": ["claude": 900],
                    "2026-11-30": ["claude": 9], "2026-12-01": ["claude": 9], "2026-12-02": ["claude": 9]]
        let s = try Self.snapshot(days, at: "2026-12-03T10:00:00+03:00")
        #expect(Standings(snapshot: s, fighters: Standings.corners, at: s.generatedAt, calendar: Self.istanbul).belt == "codex")
        // On Monday the week just over decides, and Sunday's ceremony hands the belt on.
        let monday = try Date("2026-12-07T00:01:00+03:00", strategy: .iso8601)
        let next = Standings(snapshot: s, fighters: Standings.corners, at: monday, calendar: Self.istanbul)
        #expect(next.belt == "claude" && Ceremony(next, marks: { _ in nil }, calendar: Self.istanbul) == nil)
    }

    @Test func theArenaHasThreeCorners() {
        #expect(Standings.cast([]) == ["claude", "codex", "antigravity"])
        #expect(Standings.cast(["copilot"]).count == 3 && Standings.cast(["copilot"]).contains("copilot"))
        #expect(Standings.cast(["claude", "codex", "antigravity", "copilot"]).count == 4)
    }

    @Test func blowsAreWhatWasUsedBetweenSnapshots() throws {
        var referee = Referee()
        func read(_ time: String, _ tokens: [String: Int], working: Set<String> = [], session: Double? = nil) throws -> [Referee.Call] {
            referee.read(try Self.snapshot(["2026-12-03": tokens], at: "2026-12-03T\(time)+03:00", session: session), working: working,
                         calendar: Self.istanbul)
        }
        #expect(try read("10:00:00", ["claude": 1000]).isEmpty)
        #expect(try read("10:00:05", ["claude": 301_000]) == [.blow("claude", 300_000)])
        #expect(try read("10:00:10", ["claude": 401_000], working: ["claude"]) == [.blow("claude", 100_000)])
        #expect(referee.combo("claude") == 2)
        #expect(try read("10:00:15", ["claude": 401_000, "codex": 500_000])
                == [.blow("codex", 500_000), .lead(from: "claude", to: "codex")])
        // A minute's silence ends the combo; a long one is a catch-up.
        #expect(try read("10:01:20", ["claude": 401_000, "codex": 500_000]).isEmpty && referee.combo("claude") == 0)
        #expect(try read("10:20:00", ["claude": 9_401_000, "codex": 500_000]) == [])
        #expect(referee.marks(on: "2026-12-03") == DayMarks(day: "2026-12-03", hardest: .init(tool: "codex", value: 500_000),
                                                           combo: .init(tool: "claude", value: 2)))
    }

    @Test func untilTheFirstReadThereIsProgressInsteadOfZeros() throws {
        let store = LiteStore()
        #expect(store.blankProgress == 0)
        store.handle(.snapshot(try Self.snapshot([:], at: "2026-12-03T10:00:00+03:00", state: "scanning")))
        #expect(store.blankProgress == 1)
        // With numbers from the last run there is something to show.
        store.handle(.snapshot(try Self.snapshot(["2026-12-03": ["claude": 5]], at: "2026-12-03T10:00:00+03:00", state: "scanning")))
        #expect(store.blankProgress == nil && store.scanProgress == 1)
        store.handle(.snapshot(try Self.snapshot([:], at: "2026-12-03T10:00:00+03:00")))
        #expect(store.blankProgress == nil)
        let sample = LiteStore()
        sample.rehearse(SampleData.events())
        #expect(sample.blankProgress == nil)
    }

    @Test func aLimitThatStartsOverRisesOnce() throws {
        var referee = Referee()
        func read(_ time: String, _ session: Double) throws -> [Referee.Call] {
            referee.read(try Self.snapshot([:], at: "2026-12-03T\(time)+03:00", session: session), working: [], calendar: Self.istanbul)
        }
        #expect(try read("10:00:00", 96).isEmpty)
        #expect(try read("10:05:00", 2) == [.rise("claude")])
        #expect(try read("10:06:00", 3).isEmpty)
    }

    @Test func aDayIsCelebratedOnceAndNotOnTheFirstRun() throws {
        let name = "burnrate-arena-tests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        // 2026-12-06 is a Sunday; one day each, and Claude used more.
        let days = ["2026-12-05": ["codex": 700_000], "2026-12-06": ["claude": 4_000_000], "2026-12-07": ["codex": 100]]
        let store = LiteStore(defaults: defaults)
        func ceremony(_ store: LiteStore, _ at: String) throws -> Ceremony? {
            let s = try Self.snapshot(days, at: at)
            store.handle(.snapshot(s))
            let standings = Standings(snapshot: s, fighters: Standings.corners, at: s.generatedAt, calendar: Self.istanbul)
            return store.takeCeremony(standings, calendar: Self.istanbul)
        }
        #expect(try ceremony(store, "2026-12-06T23:59:00+03:00") == nil)
        let shown = try #require(try ceremony(store, "2026-12-07T00:00:05+03:00"))
        #expect(shown.winner == "claude" && shown.points == 40 && shown.belt == "claude")
        #expect(try ceremony(store, "2026-12-07T00:01:00+03:00") == nil)
        // Nor again after a restart.
        #expect(try ceremony(LiteStore(defaults: defaults), "2026-12-07T09:00:00+03:00") == nil)
        #expect(CeremonyCard.picture(shown, locale: Locale(identifier: "en")) != nil)
    }
}

/// The fight itself, played without a screen.
struct FightTests {
    private static func corners(_ awake: Bool = true) -> [Corner] {
        [Corner(tool: "claude", isAwake: awake, agents: awake ? 9 : 0), Corner(tool: "codex", isAwake: awake),
         Corner(tool: "antigravity", isAwake: awake)]
    }

    private static func play(_ fight: Fight, seconds: Double) {
        for _ in 0..<Int(seconds * 25) { fight.step(40) }
    }

    @Test(arguments: 1...6) func nobodyLeavesTheArena(seed: Int) {
        let fight = Fight(seed: UInt64(seed), isShow: true)
        fight.update(corners: Self.corners(), leader: 0, lava: seed.isMultiple(of: 2) ? 6 : 0)
        #expect(fight.fighters.count == 3 + Fight.mostAgents)
        for _ in 0..<3000 {
            fight.step(40)
            for b in fight.fighters {
                #expect(b.x.isFinite && b.y.isFinite && (0...Fight.width - 14).contains(b.x) && (-1...Fight.top + 1).contains(b.y))
            }
        }
        #expect(fight.lastUltra > 0)
    }

    @Test func theSameSeedIsTheSameFight() {
        let fights = (0..<2).map { _ in Fight(seed: 5, isShow: true) }
        for fight in fights {
            fight.update(corners: Self.corners(), leader: 0, lava: 0)
            Self.play(fight, seconds: 20)
        }
        let place = ArenaPicture(place: ArenaPlace(ground: .ice, light: .moon))
        #expect(place.frame(of: fights[0]).dots == place.frame(of: fights[1]).dots)
    }

    @Test func withoutBlowsNobodyIsHurt() {
        let fight = Fight(seed: 2)
        fight.update(corners: Self.corners(), leader: nil, lava: 0)
        Self.play(fight, seconds: 40)
        #expect(fight.fighters.allSatisfy { $0.health == 100 } && fight.numbers.isEmpty && fight.isBusy)
    }

    @Test func everyoneAsleepComesToRest() {
        let fight = Fight(seed: 2)
        fight.update(corners: Self.corners(), leader: nil, lava: 0)
        Self.play(fight, seconds: 5)
        fight.blow(team: 1, tokens: 300_000)
        fight.update(corners: Self.corners(false), leader: nil, lava: 0)
        Self.play(fight, seconds: 30)
        #expect(!fight.isBusy && fight.fighters.count == 3)
    }

    @Test func ultrasAreRare() {
        let fight = Fight(seed: 9)
        fight.update(corners: Self.corners(), leader: nil, lava: 0)
        var starts: Set<Double> = []
        for i in 0..<1500 {
            if i.isMultiple(of: 25) { fight.blow(team: 1, tokens: 3_000_000) }
            fight.step(40)
            if let u = fight.ultra { starts.insert(u.start) }
        }
        #expect((1...3).contains(starts.count))
    }

    @Test func smallBlowsFillTheStoreForAnUltra() {
        let fight = Fight(seed: 11)
        fight.update(corners: Self.corners(), leader: nil, lava: 0)
        for _ in 0..<60 where fight.ultra == nil {
            fight.blow(team: 1, tokens: 200_000)
            Self.play(fight, seconds: 1.5)
        }
        #expect(fight.ultra != nil && fight.energy[1] < 0.2)
    }

    /// Every ultra from its charge to its end, also when two beams meet.
    @Test func everyUltraLandsAndEnds() {
        var seen: Set<Skill> = [], clashes = 0
        for seed in 1...40 {
            let fight = Fight(seed: UInt64(seed)), team = seed % 3
            fight.update(corners: Self.corners(), leader: nil, lava: 0)
            fight.energy = [0.5, 0.5, 0.5]
            fight.blow(team: team, tokens: 9_000_000)
            for _ in 0..<60 where fight.ultra == nil { fight.step(40) }
            guard let u = fight.ultra else { continue }
            seen.insert(u.skill)
            clashes += u.isClash ? 1 : 0
            let place = ArenaPicture(place: ArenaPlace(ground: .volcano, light: .moon))
            var wasHurt = false
            for _ in 0..<160 where fight.ultra != nil {
                fight.step(40)
                wasHurt = wasHurt || u.foe.isDown || u.foe.health < 100
                if seed < 13 { _ = place.frame(of: fight) }
            }
            #expect(fight.ultra == nil && wasHurt, "\(u.skill) \(seed)")
        }
        #expect(seen.count == Skill.allCases.count && clashes > 0)
    }

    @Test func aLimitNearlyGoneTurnsTheTeamRed() {
        let fight = Fight(seed: 4)
        var corners = Self.corners()
        fight.update(corners: corners, leader: nil, lava: 0)
        corners[1].isRaging = true
        fight.update(corners: corners, leader: nil, lava: 0)
        #expect(fight.cry?.shout == .rage && fight.cry?.team == 1)
        Self.play(fight, seconds: 2)
        #expect(fight.cry == nil)
    }

    // MARK: The mouse

    @MainActor @Test func aPlaceOnTheScreenIsTheDotDrawnThere() {
        let floor = ArenaView.dot(CGPoint(x: 0, y: ArenaView.size.height - Double(Raster.floor) * 3))
        #expect(floor.x == 0 && abs(floor.y) < 1)
        let corner = ArenaView.dot(CGPoint(x: ArenaView.size.width, y: 0))
        #expect(abs(corner.x - Fight.width) < 2 && abs(corner.y - Fight.top) < 2)
    }

    @Test func clicksHitWithoutHurtingAndTheFifthIsAnswered() throws {
        let fight = Fight(seed: 6)
        fight.update(corners: Self.corners(false), leader: nil, lava: 0)
        fight.step(40)
        let b = try #require(fight.head(1))
        for _ in 0..<Fight.patience {
            #expect(fight.fighter(at: b.center.x, b.center.y) === b)
            fight.poke(b.center.x - 2, b.center.y - 1)
            #expect(fight.isBusy)
            Self.play(fight, seconds: 0.2)
        }
        #expect(b.revenge != nil)
        Self.play(fight, seconds: 1)
        #expect(fight.glass != nil && b.revenge == nil)
        // Nobody was hurt, nothing was scored, and the arena goes back to sleep.
        Self.play(fight, seconds: 12)
        #expect(fight.fighters.allSatisfy { $0.health == 100 } && fight.numbers.isEmpty && !fight.isBusy)
    }

    @Test func aThrownFighterKnocksOverAnother() throws {
        let fight = Fight(seed: 6)
        fight.update(corners: Self.corners(false), leader: nil, lava: 0)
        fight.step(40)
        let b = try #require(fight.head(0)), foe = try #require(fight.head(1))
        #expect(fight.grab(b.center.x, b.center.y) && !fight.grab(60, 60))
        fight.carry(to: foe.center.x - 24, 12)
        fight.step(40)
        #expect(b.isHeld && abs(b.y - 4) < 1)
        fight.release(900, 0)
        Self.play(fight, seconds: 0.6)
        #expect(!b.isHeld && foe.hurtAt > 0 && foe.health == 100)
    }

    @Test func lightningStrikesWhereNobodyStands() {
        let fight = Fight(seed: 6)
        fight.update(corners: Self.corners(false), leader: nil, lava: 0)
        fight.step(40)
        fight.poke(20, 60)
        #expect(fight.bolts.first?.y == 19)
        Self.play(fight, seconds: 15)
        #expect(!fight.isBusy)
    }

    @Test func aUsedUpLimitLiesDownUntilItRises() throws {
        let fight = Fight(seed: 4)
        var corners = Self.corners(false)
        corners[0].isOut = true
        fight.update(corners: corners, leader: nil, lava: 0)
        Self.play(fight, seconds: 10)
        #expect(try #require(fight.head(0)).isDown && !fight.isBusy)
        corners[0].isOut = false
        fight.update(corners: corners, leader: nil, lava: 0)
        fight.rise(team: 0)
        #expect(try #require(fight.head(0)).isDown == false && fight.pillar != nil)
    }

    @Test func theCeremonyEndsAndTheFlameArrives() {
        let fight = Fight(seed: 4)
        fight.update(corners: Self.corners(), leader: 0, lava: 0)
        fight.passFlame(from: 0, to: 1)
        #expect(fight.handover != nil)
        Self.play(fight, seconds: 2)
        #expect(fight.handover == nil)
        fight.celebrate(team: 2)
        Self.play(fight, seconds: 5)
        #expect(fight.party != nil && fight.fighters.allSatisfy { $0.y < 1 })
        Self.play(fight, seconds: 8)
        #expect(fight.party == nil)
    }

    @Test func placesChangeByDayAndHour() throws {
        func place(_ time: String) throws -> ArenaPlace {
            ArenaPlace(at: try Date(time, strategy: .iso8601), calendar: ArenaScoreTests.istanbul)
        }
        #expect(Set(try (1...3).map { try place("2026-12-0\($0)T12:00:00+03:00").ground.rawValue }).count == 3)
        #expect(try place("2026-12-01T12:00:00+03:00").light == .sun && place("2026-12-01T22:59:00+03:00").light == .moon)
        #expect(try place("2026-12-01T23:00:00+03:00").light == .redMoon)
        let late = try Date("2026-12-01T23:59:00+03:00", strategy: .iso8601)
        #expect(ArenaPlace.lava(at: late, calendar: ArenaScoreTests.istanbul) > 5)
    }
}
