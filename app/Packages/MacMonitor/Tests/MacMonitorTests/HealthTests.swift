import Foundation
import Testing
@testable import MacMonitor

struct HealthTests {
    @Test func anIdleMacScoresFullMarks() {
        let health = Health.score(.init(cpuPercent: 8, memoryPercent: 55, diskPercent: 40))
        #expect(health.score == 100)
        #expect(health.grade == .excellent)
    }

    @Test func penaltiesRiseLinearlyAndStopAtTheWeight() {
        let health = Health.score(.init(cpuPercent: 72.5, diskPercent: 99))
        #expect(health.penalties.cpu == 15)
        #expect(health.penalties.disk == 20)
        #expect(health.score == 65)
        #expect(health.grade == .good)
    }

    @Test func memoryPressureSetsAFloor() {
        #expect(Health.score(.init(memoryPercent: 60, pressure: .warning)).penalties.memory == 12.5)
        #expect(Health.score(.init(pressure: .critical)).score == 75)
    }

    @Test func aFailingDriveCapsTheScore() {
        let health = Health.score(.init(smartFailing: true))
        #expect(health.score == 44)
        #expect(health.grade == .poor)
    }

    @Test func everythingBadBottomsOutAtZero() {
        let health = Health.score(.init(cpuPercent: 100, memoryPercent: 100, pressure: .critical, diskPercent: 100,
                                        cpuCelsius: 105, ioMBPerSec: 900))
        #expect(health.score == 0)
    }

    @Test func gradeThresholds() {
        #expect(Health.grade(85) == .excellent)
        #expect(Health.grade(84) == .good)
        #expect(Health.grade(65) == .good)
        #expect(Health.grade(64) == .fair)
        #expect(Health.grade(45) == .fair)
        #expect(Health.grade(44) == .poor)
    }
}

/// Reads this Mac for real: every reader answers or is honestly missing, and a tick stays cheap.
struct LiveSamplerTests {
    @Test func aTickReadsThisMacCheaply() async throws {
        let sampler = MacSampler()
        _ = sampler.sample(withProcesses: true)
        try await Task.sleep(for: .seconds(1))
        let (snapshot, tickMs) = Self.measure { sampler.sample(withProcesses: false) }
        let (_, processesMs) = Self.measure { sampler.sample(withProcesses: true) }

        let cpu = try #require(snapshot.cpu)
        #expect((0...100).contains(cpu.usage))
        #expect(cpu.clusters.reduce(0) { $0 + $1.cores.count } == ProcessInfo.processInfo.processorCount)
        let memory = try #require(snapshot.memory)
        #expect(memory.usedBytes > 0 && memory.usedBytes <= memory.totalBytes)
        #expect(snapshot.startup != nil)
        #expect((0...100).contains(snapshot.health.score))
        if let celsius = snapshot.thermal.cpu?.max { #expect((1...150).contains(celsius)) }

        let report: [String] = [
            "chip \(snapshot.machine.chip) · macOS \(snapshot.machine.osVersion)",
            "cpu \(Self.f(cpu.usage))% " + cpu.clusters.map { "\($0.name)×\($0.cores.count) \(Self.f($0.usage))%" }.joined(separator: " "),
            "load \(cpu.load.map(Self.f))",
            "memory used \(memory.usedBytes >> 20) MB of \(memory.totalBytes >> 20) MB · app \(memory.appBytes >> 20) wired "
                + "\(memory.wiredBytes >> 20) compressed \(memory.compressedBytes >> 20) · swap \(memory.swapUsedBytes >> 20) MB · \(memory.pressure)",
            "startup \(snapshot.startup.map { "\($0.availableBytes >> 30) GB free of \($0.totalBytes >> 30) GB" } ?? "-")",
            "disk io \(snapshot.diskIO.map { "r \(Int($0.readBytesPerSec / 1024)) KB/s w \(Int($0.writeBytesPerSec / 1024)) KB/s" } ?? "-")",
            "net \(snapshot.network.map { "↓ \(Int($0.downBytesPerSec / 1024)) KB/s ↑ \(Int($0.upBytesPerSec / 1024)) KB/s" } ?? "-")",
            "thermal cpu \(snapshot.thermal.cpu.map { "\(Self.f($0.average))/\(Self.f($0.max))" } ?? "-") gpu "
                + "\(snapshot.thermal.gpu.map { Self.f($0.max) } ?? "-") ssd \(snapshot.thermal.ssd.map { Self.f($0.max) } ?? "-") "
                + "memory \(snapshot.thermal.memory.map { Self.f($0.max) } ?? "missing") state \(snapshot.thermal.state)",
            "fans \(snapshot.fans.map { "\(Int($0.rpm)) rpm (\(Int($0.percent))%)" })",
            "power system \(snapshot.power.systemWatts.map(Self.f) ?? "-") W cpu \(snapshot.power.cpuWatts.map(Self.f) ?? "-") W "
                + "gpu \(snapshot.power.gpuWatts.map(Self.f) ?? "-") W",
            "gpu \(snapshot.gpuUsage.map(Self.f) ?? "-")%",
            "smart \(snapshot.smart.map { "\($0.name ?? "?") built-in \($0.builtIn.map(String.init) ?? "?") failing \($0.failing) used \($0.percentUsed)% \($0.celsius.map(Self.f) ?? "-")°C" } ?? "missing")",
            "health \(snapshot.health.score) \(snapshot.health.grade)",
            "tick cpu time \(Self.f(tickMs)) ms · with processes \(Self.f(processesMs)) ms",
        ]
        print(report.map { "[mac] " + $0 }.joined(separator: "\n"))
        #expect(tickMs < 50, "a tick without processes should cost a few ms of CPU")
    }

    private static func f(_ v: Double) -> String { String(format: "%.1f", v) }

    /// The value and this thread's CPU time for it in milliseconds; other tests running in parallel do not count.
    private static func measure<T>(_ body: () -> T) -> (T, Double) {
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let value = body()
        return (value, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e6)
    }
}
