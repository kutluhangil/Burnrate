import Foundation
import Testing
@testable import MacMonitor

struct HistoryTests {
    static func point(_ minutes: Double, cpu: Double = 10) -> HistoryPoint {
        HistoryPoint(at: Date(timeIntervalSince1970: 1_800_000_000 + minutes * 60), cpu: cpu, memory: 50,
                     cpuCelsius: 60, diskFreeBytes: 1 << 40)
    }

    @Test func keepsOnePointPerFiveMinutes() {
        var history = SystemHistory()
        let added = [history.add(Self.point(0)), history.add(Self.point(2)), history.add(Self.point(4.6))]
        #expect(added == [true, false, true])
        #expect(history.points.count == 2)
    }

    @Test func dropsPointsOlderThanSevenDays() {
        var history = SystemHistory()
        for step in 0...(8 * 24 * 12) { history.add(Self.point(Double(step) * 5)) }
        let span = history.points.last!.at.timeIntervalSince(history.points.first!.at)
        #expect(span <= SystemHistory.keep && span > SystemHistory.keep - 600)
    }

    @Test func savesAndLoads() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "burnrate-history-\(UUID().uuidString)/h.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var history = SystemHistory()
        history.add(Self.point(0, cpu: 12.5))
        history.add(Self.point(5, cpu: 40))
        history.save(to: url)
        #expect(SystemHistory.load(from: url) == history)
        #expect(SystemHistory.load(from: url.appending(path: "missing")).points.isEmpty)
    }

    @MainActor @Test func keepAwakeTogglesAndReleases() {
        let awake = KeepAwake()
        awake.set(true)
        #expect(awake.isOn)
        awake.toggle()
        #expect(!awake.isOn)
    }
}
