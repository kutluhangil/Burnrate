import Foundation
import Testing
import UsageCore
@testable import UsageTools

struct DockerTests {
    /// Written by the Go core's TestGoldenReport, so both sides read the same encoding.
    static let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../../../../core/testdata/docker-v1.json")
        .standardizedFileURL

    static func report() throws -> DockerReport {
        try Snapshot.decoder().decode(DockerReport.self, from: Data(contentsOf: fixture))
    }

    @Test func decodesSharedFixture() throws {
        let report = try Self.report()
        #expect(report.isRunning && report.serverVersion == "29.0.0")
        #expect(report.containers.count == 4 && report.running == 3 && report.unhealthy == 1)
        let web = report.containers[2]
        #expect(web.composeProject == "shop" && web.health == "unhealthy" && web.cpuPercent == 112.4)
        #expect(report.containers[3].cpuPercent == nil && report.containers[0].health == nil)
        #expect(report.projects.map(\.name) == ["shop", ""])
        #expect(report.disk.first?.reclaimableBytes == 8_515_000_000)
    }

    @Test func totalsCoverRunningContainersOnly() throws {
        let report = try Self.report()
        #expect(abs((report.cpuPercent ?? 0) - 114.18) < 0.001)
        // Unwrapped first: comparing the optional with a literal makes #expect read past it (Address Sanitizer).
        let memory = try #require(report.memoryBytes)
        #expect(memory == 20_552_090 + 101_502_157 + 480 * 1024 * 1024)
        #expect(report.diskBytes == 8_515_000_000 + 86_320_000)
    }

    @Test func notRunningHasNoTotals() throws {
        let json = #"{"type":"docker","read_at":"2026-12-09T21:00:00Z","state":"not_running","containers":[],"projects":[],"disk":[]}"#
        let report = try Snapshot.decoder().decode(DockerReport.self, from: Data(json.utf8))
        #expect(!report.isRunning && report.cpuPercent == nil && report.memoryBytes == nil)
    }
}
