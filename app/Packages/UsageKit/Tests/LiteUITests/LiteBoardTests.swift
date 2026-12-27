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

    @Test(arguments: [(0.0, 5.0, UsageWeather.clear), (1, 5, .light), (5, 5, .steady), (10, 5, .busy), (20, 5, .heavy), (3, 0, .steady)])
    func weatherFollowsTheUsualHour(value: Double, typical: Double, expected: UsageWeather) {
        #expect(UsageWeather(value: value, typical: typical) == expected)
    }

    @Test func readsTheLastSixHoursFromTheSharedFixture() throws {
        let snapshot = try Self.shared()
        let now = try Date("2026-12-03T10:15:00+03:00", strategy: .iso8601)
        let board = LiteBoard(snapshot: snapshot, measure: .cost, at: now, calendar: Self.istanbul)
        #expect(board.slots.map(\.hour) == [5, 6, 7, 8, 9, 10])
        #expect(board.slots.map(\.value) == [0, 0, 0, 21.1, 15.3, 6.1])
        // A quarter of the hour has passed, so $6.1 stands beside a quarter of the usual $6.2.
        #expect(board.now == .heavy && board.slots[3].weather == .heavy && board.slots[0].weather == .clear)
        #expect(board.skyline.count == 24 && board.skyline[21] == 1 && board.skyline.last == 6.1 / 21.1)
        #expect(LiteBoard(snapshot: snapshot, measure: .tokens, at: now, calendar: Self.istanbul).skyline[11] > 0)
        #expect(board.days.count == 7 && board.days[0].isToday)
        // Yesterday's two tools overlapped by five minutes, which count once.
        #expect(board.days[1].activeS == 20400)
        // No hook and no plan estimate; a limit that ran out before its reset is not a reading.
        #expect(board.limits.count == 3 && board.limits.allSatisfy(\.isReading))
    }

    @Test func dotsOfADaySplitItsLengthByTool() {
        let day = LiteBoard.DayRow(date: .now, value: 50, activeS: 0, weather: .steady,
                                   parts: [("claude", 30), ("codex", 19), ("gemini", 1)], isToday: true)
        let dots = LiteBoard.dots(day, scaleMax: 100, count: 20)
        #expect(dots.map(\.id) == ["claude", "codex"] && dots.map(\.dots) == [6, 4])
        let tiny = LiteBoard.DayRow(date: .now, value: 0.01, activeS: 0, weather: .light, parts: [("codex", 0.01)], isToday: false)
        #expect(LiteBoard.dots(tiny, scaleMax: 100).map(\.dots) == [1]) // some use is never an empty row
    }

    @Test func scaleEndsOnAnEvenRoundNumber() {
        #expect([0, 3.2, 43.7, 61, 99, 184].map(LiteBoard.niceCeiling) == [1, 4, 60, 80, 100, 200])
    }

    @Test func shortNumbersFitTheDotFont() {
        let us = Locale(identifier: "en_US")
        func money(_ v: Double) -> String { ShortNumber.text(v, measure: .cost, currency: .usd, locale: us) }
        #expect([0, 6.12, 9.96, 184.4, 999.7, 12_340].map(money) == ["$0", "$6.1", "$10", "$184", "$1K", "$12K"])
        #expect(ShortNumber.text(8_230_000, measure: .tokens, currency: .usd, locale: us) == "8.2M")
        let lira = CurrencyDisplay(code: "TRY", rate: 50)
        #expect(ShortNumber.text(6.12, measure: .cost, currency: lira, locale: Locale(identifier: "tr_TR")) == "₺306")
    }

    @Test func emptySnapshotIsAClearSky() {
        let board = LiteBoard(snapshot: nil, measure: .cost, at: .now)
        #expect(board.now == .clear && board.skyline.isEmpty && board.tools.isEmpty && board.limits.isEmpty)
    }

    @Test func sampleDataGoesThroughTheDecoder() throws {
        let events = SampleData.events(at: .now)
        guard case .snapshot(let s)? = events.first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s, measure: .cost, at: .now)
        #expect(board.tools == ["claude", "codex", "antigravity"] && board.slots.last?.value == 3.4)
        #expect(events.count == 2 && s.periods.count == 5)
    }
}

struct SkySceneTests {
    static func scene(_ weather: UsageWeather, hour: Double, tick: Int = 0, skyline: [Double] = []) -> SkyScene {
        SkyScene(sky: weather.sky(working: 1), hour: hour, moonAge: 0.5, skyline: skyline, tick: tick)
    }

    @Test func sunByDayMoonByNightRainWhenBusy() {
        #expect(Self.scene(.clear, hour: 12).dots.contains(.sun))
        let night = Self.scene(.clear, hour: 23).dots
        #expect(night.contains(.moon) && night.contains(.star) && !night.contains(.sun) && !night.contains(.moonDark))
        let busy = Self.scene(.busy, hour: 12).dots
        #expect(busy.contains(.rain) && !busy.contains(.sun))
        #expect(Self.scene(.heavy, hour: 12).dots.contains(.bolt))
    }

    /// Every weather, hour and a long run of frames draws without leaving the grid or its ground.
    @Test func everyFrameStaysAboveTheGround() {
        for weather in UsageWeather.allCases {
            for tick in stride(from: 0, to: 100_000, by: 1237) {
                let s = Self.scene(weather, hour: Double(tick % 24), tick: tick, skyline: Array(repeating: 1, count: 24))
                #expect(s.dots[((SkyScene.ground + 1) * SkyScene.cols)...].allSatisfy { $0 == .off })
            }
        }
    }

    @Test func skylineStandsOnTheHorizon() {
        let s = Self.scene(.clear, hour: 12, skyline: Array(repeating: 0, count: 23) + [1])
        #expect((1...SkyScene.skylineRows).allSatisfy { s[SkyScene.cols - 1, SkyScene.ground - $0] == .skyline })
        #expect(s[0, SkyScene.ground] == .horizon && s[0, SkyScene.ground - 1] != .skyline)
    }

    @Test func moonAgeTurnsOverAtNewMoon() throws {
        #expect(abs(Sky.moonAge(try Date("2026-09-26T16:49:00Z", strategy: .iso8601)) - 0.5) < 0.001)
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
