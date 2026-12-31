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
        let board = LiteBoard(snapshot: snapshot)
        #expect(!board.tools.isEmpty && board.tools.map(\.cost) == board.tools.map(\.cost).sorted(by: >))
        #expect(board.limits.count <= LiteBoard.mostLimits)
        // A window that started over after its reading is not a reading any more.
        #expect(board.limits.flatMap(\.windows).allSatisfy { $0.source != .stale })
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
        let board = LiteBoard(snapshot: nil)
        #expect(board.tools.isEmpty && board.limits.isEmpty)
    }

    @Test func sampleDataGoesThroughTheDecoder() throws {
        let events = SampleData.events(at: .now)
        guard case .snapshot(let s)? = events.first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s)
        #expect(board.tools.map(\.id) == ["claude", "codex", "antigravity"] && board.limits.map(\.id) == ["claude", "codex", "antigravity"])
        #expect(board.limits[0].isEstimate && !board.limits[1].isEstimate && board.limits[2].isClear)
        #expect(board.limits.prefix(2).allSatisfy { $0.windows.map(\.window) == ["session", "weekly"] })
        #expect(events.count == 2 && s.periods.count == 5)
    }

    /// Three columns at most: a tool at work is never the one left out.
    @Test func aToolAtWorkHasAColumn() throws {
        guard case .snapshot(let s)? = SampleData.events(at: .now).first else { Issue.record("no snapshot"); return }
        let board = LiteBoard(snapshot: s, working: ["copilot"])
        #expect(board.limits.map(\.id) == ["claude", "codex", "copilot"])
    }
}

struct ToolCharacterTests {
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
}

@MainActor
struct LiteSettingsTests {
    /// A Mac in Turkey starts with lira and one in Germany with euros; what the user chose stays.
    @Test(arguments: [("TR", "TRY"), ("DE", "EUR"), ("FR", "EUR"), ("US", "USD"), ("GB", "USD"), ("JP", "USD")])
    func currencyFollowsTheRegionUntilChosen(region: String, code: String) throws {
        let name = "tokenjutsu-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = LitePreferences(defaults: defaults, region: Locale.Region(region))
        #expect(prefs.currency == code)
        #expect(prefs.coreFlags(providers: LiteTools.providers).contains("--no-fx") == (code == "USD"))
        prefs.currency = "USD"
        #expect(LitePreferences(defaults: defaults, region: Locale.Region(region)).currency == "USD")
        #expect(CurrencyDisplay.usual(in: nil) == "USD")
    }

    @Test func languageIsTheAppsOwnAndCanGoBack() throws {
        let name = "tokenjutsu-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(AppLanguage.chosen(defaults, domain: name) == .system)
        AppLanguage.turkish.choose(defaults)
        #expect(AppLanguage.chosen(defaults, domain: name) == .turkish)
        defaults.set(["en-US"], forKey: "AppleLanguages")
        #expect(AppLanguage.chosen(defaults, domain: name) == .english)
        AppLanguage.system.choose(defaults)
        #expect(AppLanguage.chosen(defaults, domain: name) == .system)
    }

    @Test func onlyOpenFoldersReachTheCore() throws {
        let name = "tokenjutsu-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = LitePreferences(defaults: defaults, region: .unitedStates)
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
        // Behind a link the file may have another name.
        let linked = empty.appending(path: "claude-state.json")
        try Data(#"{"cachedUsageUtilization": {}}"#.utf8).write(to: linked)
        #expect(ToolFolder.claudeLimits.matches(linked))
    }
}
