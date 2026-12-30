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
        #expect(board.tools.isEmpty && board.limits.isEmpty)
        #expect(Skyline(days: board.days).houses.joined().isEmpty)
    }

    @Test func sampleDataGoesThroughTheDecoder() throws {
        let events = SampleData.events(at: .now)
        guard case .snapshot(let s)? = events.first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s, measure: .cost, at: .now)
        #expect(board.tools.map(\.id) == ["claude", "codex", "antigravity"] && board.limits.map(\.id) == ["claude", "codex", "antigravity"])
        #expect(board.limits[0].isEstimate && !board.limits[1].isEstimate && board.limits[2].isClear)
        #expect(board.limits.prefix(2).allSatisfy { $0.windows.map(\.window) == ["session", "weekly"] })
        #expect(events.count == 2 && s.periods.count == 5)
    }

    /// Three columns at most: a tool at work is never the one left out.
    @Test func aToolAtWorkHasAColumn() throws {
        guard case .snapshot(let s)? = SampleData.events(at: .now).first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s, measure: .cost, working: ["copilot"], at: .now)
        #expect(board.limits.map(\.id) == ["claude", "codex", "copilot"])
    }
}

struct SkylineTests {
    private static func day(_ parts: [(String, Double)]) -> LiteBoard.DayBar {
        .init(date: .now, parts: parts.map { .init(id: $0.0, value: $0.1) })
    }

    @Test func aHouseIsAsTallAsItsDay() {
        let days = [[("claude", 100)], [], [("codex", 0.01)], [("claude", 25), ("codex", 25)]]
        let line = Skyline(days: days.map(Self.day))
        let heights = line.houses.map { Set($0.map(\.y)).count }
        #expect(heights == [Skyline.rows, 0, 2, 7]) // some use is never an empty lot
        let inks = line.houses.map { $0.map(\.ink) }
        #expect(inks[0].contains(.roof) && inks[3].contains(.today) && !inks[0].contains(.today))
        #expect(inks[3].contains(.window("claude")) && inks[3].contains(.window("codex")))
    }

    @Test(arguments: [LiteBoard.shortSpan, LiteBoard.longSpan]) func theHousesFillTheStreet(_ count: Int) {
        let line = Skyline(days: (1...count).map { Self.day([("claude", Double($0))]) })
        #expect(line.houses.joined().allSatisfy { (2..<44).contains($0.x) && (0..<Skyline.rows).contains($0.y) })
        #expect(line.day(atColumn: 2) == 0 && line.day(atColumn: 43) == count - 1)
        #expect(line.day(atColumn: 1) == nil && line.day(atColumn: 44) == nil)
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

    @Test func everyToolStandsInItsSlot() {
        let crew = [("claude", true), ("codex", false), ("antigravity", true)].map { Stage.Player(tool: $0.0, isWorking: $0.1) }
        for tick in stride(from: 0, to: 100_000, by: 1237) {
            let stage = Stage(crew: crew, tick: tick, coin: tick % 9)
            var slots: [UInt32: Set<Int>] = [:]
            stage.eachDot { x, _, rgb in slots[rgb, default: []].insert(x * 3 / Stage.cols) }
            for (i, player) in crew.enumerated() { #expect(slots[ToolCharacter.of(player.tool).color]?.contains(i) == true) }
        }
    }

    @Test func nobodyAtWorkIsAsleep() {
        let asleep = Stage(crew: [.init(tool: "codex", isWorking: false)], tick: 3)
        let awake = Stage(crew: [.init(tool: "codex", isWorking: true)], tick: 3)
        #expect(Self.lit(asleep, "codex") && Self.lit(awake, "codex") && asleep.dots != awake.dots)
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
        #expect(!ToolFolder.claudeLimits.matches(empty.appending(path: "settings.json")))
        #expect(ToolFolder.claudeLimits.matches(empty.appending(path: ".claude.json")))
    }
}
