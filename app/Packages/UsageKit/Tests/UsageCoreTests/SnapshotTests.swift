import Foundation
import Testing
@testable import UsageCore

struct SnapshotTests {
    /// The shared fixture lives with the Go core so all three decoders read the same file.
    static let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../../../../core/testdata/snapshot-v1.json")
        .standardizedFileURL

    @Test func decodesSharedFixture() throws {
        let snapshot = try Snapshot.decoder().decode(Snapshot.self, from: Data(contentsOf: Self.fixture))
        #expect(snapshot.v == Snapshot.version)
        #expect(Set(snapshot.periods.keys) == Set(Snapshot.periodIDs))

        let today = try #require(snapshot.periods["today"])
        #expect(today.byProvider.first?.topModel == "claude-opus-5-5")
        #expect(today.tokens.total == today.tokens.input + today.tokens.output + today.tokens.cacheRead + today.tokens.cacheWrite)
        #expect(snapshot.periods["all"]?.start == nil)
        #expect(snapshot.daily.first?.providers["claude"]?.cost == 107.98)
        #expect(snapshot.coverage.sources["gemini"] == "missing")
        #expect(today.projects.first?.name == "Burnrate" && today.projects.first?.providers == ["claude", "codex"])
        #expect(snapshot.periods["week"]?.projects.isEmpty == true)
        #expect(snapshot.periods["month"]?.forecast == 2450.67 && today.forecast == nil)
        #expect(snapshot.coverage.files?["claude"] == 120)
        #expect(snapshot.fx?.rates["TRY"] == 50.883)

        let limits = snapshot.measuredLimits
        #expect(limits.map(\.id) == ["claude", "codex", "antigravity", "copilot", "copilot"])
        #expect(Set(limits.map(\.key)).count == limits.count)
        #expect(limits.first?.source == "statusline" && limits.first?.windows.map(\.id) == ["session", "weekly"])
        #expect(limits[1].plan == "plus" && limits[1].windows.first?.minutes == 10080)
        #expect(limits[2].windows.first?.minutes == nil && limits[2].windows.first?.usedPercent == 100)
        #expect(limits[3].windows.first?.isStale == true)
        #expect(limits[0].windows[1].pace?.risk == "over" && limits[0].windows[0].pace?.exhaustsAt == nil)
        #expect(limits[4].isEstimate && limits[4].windows.first?.confidence == "derived")
        #expect(snapshot.agentBurst?.factor == 6.5)
        #expect(snapshot.hourly?.typicalCost == 6.2 && snapshot.hourly?.hours.last?.tokens == 8_200_000)
        #expect(snapshot.recent.map(\.provider) == ["claude", "codex"] && snapshot.recent[1].model == nil)
    }

    @Test func decodesFractionalSecondDates() throws {
        let text = """
            {"v":1,"generated_at":"2026-12-03T00:10:55.807945+03:00","currency":"USD",\
            "scan":{"state":"ready","progress":1},"periods":{},"daily":[],\
            "coverage":{"unpriced_models":[],"sources":{}}}
            """
        let snapshot = try Snapshot.decoder().decode(Snapshot.self, from: Data(text.utf8))
        #expect(snapshot.periods.isEmpty)
        #expect(snapshot.measuredLimits.isEmpty) // a core before 0.6 sends no limits
        #expect(snapshot.recent.isEmpty && snapshot.agentBurst == nil && snapshot.hourly == nil)
    }
}
