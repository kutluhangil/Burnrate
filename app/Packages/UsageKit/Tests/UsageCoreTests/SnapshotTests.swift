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
    }

    @Test func decodesFractionalSecondDates() throws {
        let text = """
            {"v":1,"generated_at":"2026-12-03T00:10:55.807945+03:00","currency":"USD",\
            "scan":{"state":"ready","progress":1},"periods":{},"daily":[],\
            "coverage":{"unpriced_models":[],"sources":{}}}
            """
        let snapshot = try Snapshot.decoder().decode(Snapshot.self, from: Data(text.utf8))
        #expect(snapshot.periods.isEmpty)
    }
}
