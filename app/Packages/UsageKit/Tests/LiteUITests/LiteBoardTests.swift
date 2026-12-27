import Foundation
import Testing
@testable import LiteUI
@testable import UsageCore

struct LiteBoardTests {
    static var istanbul: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }

    static func shared() throws -> Snapshot {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../../core/testdata/snapshot-v1.json").standardizedFileURL
        return try Snapshot.decoder().decode(Snapshot.self, from: Data(contentsOf: url))
    }

    @Test func arrangesTheSharedFixture() throws {
        let snapshot = try Self.shared()
        let now = try Date("2026-12-03T10:15:00+03:00", strategy: .iso8601)
        let board = LiteBoard(snapshot: snapshot, measure: .cost, at: now, calendar: Self.istanbul)
        #expect(board.days.count == LiteBoard.shortSpan && board.days.last?.date == Self.istanbul.startOfDay(for: now))
        #expect(board.activity.count == 24 && board.activity[21] == 3 && board.activity.last ?? 0 > 0)
        #expect(!board.tools.isEmpty && board.tools.map(\.cost) == board.tools.map(\.cost).sorted(by: >))
        #expect(board.limits.count <= LiteBoard.mostLimits)
        // A window that started over after its reading is not a reading any more.
        #expect(board.limits.flatMap(\.windows).allSatisfy { $0.source != .stale })
        let year = LiteBoard(snapshot: snapshot, measure: .cost, period: "year", at: now, calendar: Self.istanbul)
        #expect(year.days.count == LiteBoard.longSpan)
    }

    @Test func dotsOfADaySplitItsHeightByTool() {
        let parts = [("claude", 30.0), ("codex", 19), ("gemini", 1)].map { LiteBoard.Part(id: $0, value: $1) }
        let day = LiteBoard.DayBar(date: .now, parts: parts)
        let dots = LiteBoard.dots(day, peak: 100, rows: 20)
        #expect(dots.map(\.id) == ["claude", "codex"] && dots.map(\.dots) == [6, 4])
        let tiny = LiteBoard.DayBar(date: .now, parts: [.init(id: "codex", value: 0.01)])
        #expect(LiteBoard.dots(tiny, peak: 100, rows: 7).map(\.dots) == [1]) // some use is never an empty column
    }

    @Test func activeTimeSharesFillTheStrip() {
        let shares = LiteBoard.share([("claude", 1000), ("codex", 1), ("gemini", 1)], dots: 19)
        #expect(shares.reduce(0) { $0 + $1.dots } == 19 && shares.allSatisfy { $0.dots >= 1 })
        #expect(LiteBoard.share([], dots: 19).isEmpty)
    }

    @Test func anEstimateOverItsPlanIsNoReading() {
        func claude(_ readings: [(String, Double)], _ source: LimitCard.Source = .estimate) -> LiteBoard.ToolLimit {
            .init(id: "claude", windows: readings.map {
                LimitCard(provider: "claude", window: $0.0, label: $0.0, usedPercent: $0.1,
                          resetsAt: nil, source: source, pace: nil, plan: nil)
            })
        }
        #expect(claude([("session", 105), ("weekly", 196)]).tightest == nil)
        #expect(claude([("session", 40), ("weekly", 196)]).tightest?.window == "session")
        #expect(claude([("weekly", 100)]).tightest != nil && claude([("weekly", 120)], .measured).tightest != nil)
    }

    @Test func aToolWithoutAReadingSaysWhy() {
        let claude = LiteBoard.ToolLimit(id: "claude", windows: []), agy = LiteBoard.ToolLimit(id: "antigravity", windows: [])
        #expect(claude.canEstimate && !claude.isClear && agy.isClear && !agy.canEstimate)
    }

    @Test func shortNumbersFitTheDotFont() {
        let us = Locale(identifier: "en_US")
        func money(_ v: Double) -> String { ShortNumber.text(v, measure: .cost, currency: .usd, locale: us) }
        #expect([0, 6.12, 9.96, 184.4, 999.7, 12_340].map(money) == ["$0", "$6.1", "$10", "$184", "$1K", "$12K"])
        #expect(ShortNumber.text(8_230_000, measure: .tokens, currency: .usd, locale: us) == "8.2M")
        let lira = CurrencyDisplay(code: "TRY", rate: 50)
        #expect(ShortNumber.text(6.12, measure: .cost, currency: lira, locale: Locale(identifier: "tr_TR")) == "₺306")
    }

    @Test func emptySnapshotIsAnEmptyBoard() {
        let board = LiteBoard(snapshot: nil, measure: .cost, at: .now)
        #expect(board.tools.isEmpty && board.limits.isEmpty && board.activity.allSatisfy { $0 == 0 })
        let score = Score(snapshot: nil, measure: .cost, at: .now)
        #expect(score.level == 0 && score.streak == 0 && score.badges.allSatisfy { !$0.earned })
    }

    @Test func sampleDataGoesThroughTheDecoder() throws {
        let events = SampleData.events(at: .now)
        guard case .snapshot(let s)? = events.first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s, measure: .cost, at: .now)
        #expect(board.tools.map(\.id) == ["claude", "codex", "antigravity"] && board.limits.map(\.id) == ["claude", "codex", "antigravity"])
        #expect(board.limits[0].isEstimate && !board.limits[1].isEstimate && board.limits[2].isClear)
        let score = Score(snapshot: s, measure: .cost, at: .now)
        #expect(score.streak == 126 && score.best > 50 && score.badges.count == 8)
        #expect(events.count == 2 && s.periods.count == 5)
    }

    @Test func longestRunStopsAtAGap() {
        #expect(Score.longestRun(["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-03"]) == 3)
        #expect(Score.longestRun([]) == 0)
    }
}

struct StageTests {
    private static func lit(_ stage: Stage, _ provider: String) -> Bool { stage.dots.contains(ToolCharacter.of(provider).color) }

    @Test func everyPictureFitsItsGrid() {
        for provider in LiteTools.providers {
            let character = ToolCharacter.of(provider)
            for art in [character.working(0), character.working(1), character.asleep] {
                #expect(art.height == ToolCharacter.height && art.rows.allSatisfy { $0.count == ToolCharacter.width }, "\(provider)")
                #expect(art.rows.joined().allSatisfy { $0 == "." || character.inks[$0] != nil }, "\(provider)")
            }
        }
        #expect(Set(LiteTools.providers.map { ToolCharacter.of($0).color }).count == LiteTools.providers.count)
    }

    @Test func theToolsAtWorkAreOnStage() {
        let two = Stage(cast: ["claude", "antigravity"], resting: "codex", tick: 3)
        #expect(Self.lit(two, "claude") && Self.lit(two, "antigravity") && !Self.lit(two, "codex"))
        #expect(Self.lit(Stage(cast: [], resting: "codex", tick: 3), "codex"))
    }

    /// Any cast, a long run of frames and a coin draw without leaving the grid or its ground.
    @Test func everyFrameStaysAboveTheGround() {
        for count in 0...LiteTools.providers.count {
            for tick in stride(from: 0, to: 100_000, by: 1237) {
                let stage = Stage(cast: Array(LiteTools.providers.prefix(count)), resting: "gemini", tick: tick, coin: tick % 9)
                #expect(stage.dots[((Stage.ground + 1) * Stage.cols)...].allSatisfy { $0 == nil })
            }
        }
    }
}

@MainActor
struct LiteSettingsTests {
    @Test func onlyOpenFoldersReachTheCore() throws {
        let name = "burnrate-lite-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = LitePreferences(defaults: defaults)
        #expect(prefs.coreFlags(providers: ["claude"]) == ["--no-fx", "--disable", "codex,antigravity,gemini,copilot"])
        prefs.plans["claude"] = "max-5x"
        #expect(prefs.coreFlags(providers: LiteTools.providers) == ["--no-fx", "--plan", "claude=max-5x"])
        prefs.plans["claude"] = nil
        prefs.currency = "TRY"
        prefs.updatePrices = false
        #expect(prefs.coreFlags(providers: LiteTools.providers) == ["--offline"])

        let folders = FolderAccess(defaults: defaults)
        #expect(folders.environment.isEmpty && folders.providers.isEmpty)
        let empty = FileManager.default.temporaryDirectory.appending(path: name)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        folders.allow(empty, for: ToolFolder.all[0])
        #expect(folders.problems["claude"] == .wrongFolder && folders.open.isEmpty)
    }
}
