import AppKit
import Foundation
import MacMonitor
import SwiftUI
import Testing
@testable import UsageCore
import UsageTools
@testable import UsageUI

@MainActor
struct DashboardTests {
    static func dockerReport() throws -> DockerReport {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../../core/testdata/docker-v1.json").standardizedFileURL
        return try Snapshot.decoder().decode(DockerReport.self, from: Data(contentsOf: url))
    }

    @Test func alertsForHotCPULowDiskCriticalMemoryAndUnhealthyContainers() throws {
        var mac = try PanelSnapshotTests.macSnapshot()
        #expect(SystemAlerts.mac(mac).isEmpty)
        mac.thermal.cpu?.max = 93
        mac.volumes[0].availableBytes = 12 << 30
        mac.memory?.pressure = .critical
        #expect(SystemAlerts.mac(mac).map(\.id) == ["hotCPU", "lowDisk", "memory"])
        #expect(SystemAlerts.docker(try Self.dockerReport()).map(\.id) == ["container:shop-web-1"])
    }

    @Test func anAlertRepeatsAtMostEveryThirtyMinutes() throws {
        let name = UserDefaults.testSuiteName("burnrate-alerts")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removeTestSuite(name) }
        let throttle = AlertThrottle(defaults: defaults)
        let alert = SystemAlert(id: "hotCPU", kind: .hotCPU, title: "", body: "")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(throttle.shouldFire(alert, now: start))
        #expect(!throttle.shouldFire(alert, now: start.addingTimeInterval(29 * 60)))
        #expect(throttle.shouldFire(alert, now: start.addingTimeInterval(31 * 60)))
    }

    @Test func heatmapEndsWithThisWeekAndLeavesTheFutureBlank() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2
        let now = Date(timeIntervalSince1970: 1_796_774_400) // Wed 9 Dec 2026, 00:00 UTC
        let daily = [Snapshot.Day(date: "2026-12-08", activeS: nil, providers: ["claude": .init(cost: 12.5, tokens: 10, activeS: 60)])]
        let cells = HeatmapTile.grid(daily: daily, now: now, calendar: calendar)
        #expect(cells.count == HeatmapTile.weeks * 7)
        let last = Array(cells.suffix(7))
        #expect(last[1].cost == 12.5 && last[2].cost == 0 && last[3].cost == nil)
    }

    @Test func rendersDashboardTabs() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removeTestSuite(name) }
        let prefs = Preferences(defaults: defaults)
        let store = UsageStore()
        store.handle(.snapshot(try PanelSnapshotTests.snapshotWithRecentDays()))
        if let quota = PanelSnapshotTests.quota() { store.handle(quota) }
        var history = SystemHistory()
        let end = Date(timeIntervalSince1970: 1_796_774_400)
        for step in stride(from: 7 * 24 * 12, through: 0, by: -1) {
            let t = Double(step)
            history.add(HistoryPoint(at: end.addingTimeInterval(-t * 300), cpu: 20 + 15 * sin(t / 40) + Double(step % 7),
                                     memory: 70 + 8 * sin(t / 90), cpuCelsius: 55 + 10 * sin(t / 40), diskFreeBytes: 1 << 40))
        }
        var mac = try PanelSnapshotTests.macSnapshot()
        mac.processes = [RunningProcess(pid: 1, name: "Xcode", cpu: 84.2, memoryBytes: 3 << 30, powerWatts: 4.1),
                         RunningProcess(pid: 2, name: "Safari", cpu: 12.5, memoryBytes: 1 << 30, powerWatts: 0.8),
                         RunningProcess(pid: 3, name: "burnrate-core", cpu: 0.4, memoryBytes: 40 << 20, powerWatts: 0)]
        let monitor = MacMonitor(preview: mac, cpuHistory: PanelSnapshotTests.cpuHistory,
                                 gpuHistory: PanelSnapshotTests.gpuHistory, history: history)
        let docker = DockerMonitor(preview: try Self.dockerReport())
        for tab in DashboardView.Tab.allCases {
            let view = DashboardView(store: store, prefs: prefs, mac: monitor, docker: docker, keepAwake: nil,
                                     actions: DashboardActions(), tab: .constant(tab))
                .frame(width: 1040, height: 1180)
            try await PanelSnapshotTests().render(view, to: URL(fileURLWithPath: dir).appendingPathComponent("dashboard-\(tab.rawValue).png"))
        }
    }
}
