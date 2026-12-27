import Foundation
import Testing
@testable import MacMonitor
@testable import MacVitals

/// The QuotaDeck sysmon tests, rewritten for the Swift readers.
struct ReaderTests {
    @Test func rateIsBytesPerSecondAndNeverNegative() {
        #expect(rate(1_000, 3_000, seconds: 2) == 1_000)
        #expect(rate(5_000, 10, seconds: 1) == 0)
        #expect(rate(0, 10, seconds: 0) == 0)
    }

    // MARK: CPU

    @Test func usageIsBusyTicksOverAllTicks() {
        let before: [CPUReader.Ticks] = [[100, 50, 800, 0], [0, 0, 0, 0]]
        let after: [CPUReader.Ticks] = [[160, 70, 900, 20], [0, 0, 100, 0]]
        #expect(CPUReader.coreUsage(before, after) == [50, 0])
        #expect(CPUReader.busyShare(before, after) == 100.0 * 100 / 300)
    }

    @Test func countersThatWrapStillGiveADelta() {
        #expect(CPUReader.coreUsage([[UInt32.max - 9, 0, 0, 0]], [[10, 0, 20, 0]]) == [50])
    }

    @Test func firstSampleHasNoUsage() {
        #expect(CPUReader.busyShare([], [[1, 1, 1, 1]]) == nil)
    }

    @Test func clustersTakeAppleNamesByCoreCount() {
        // Mac mini M6: cpu0–5 E, cpu6–7 P, cpu8–11 M.
        let cores = (0..<12).map { (id: $0, kind: $0 < 6 ? "E" : $0 < 8 ? "P" : "M") }
        let levels = [(name: "Super", count: 2), (name: "Performance", count: 4), (name: "Efficiency", count: 6)]
        let layout = CPUReader.layout(cores: cores, levels: levels)
        #expect(layout.map(\.name) == ["Efficiency", "Super", "Performance"])
        #expect(layout.map(\.count) == [6, 2, 4])
    }

    @Test func equalCountsFallBackToTheClusterLetter() {
        let cores = (0..<8).map { (id: $0, kind: $0 < 4 ? "E" : "P") }
        let levels = [(name: "Performance", count: 4), (name: "Efficiency", count: 4)]
        #expect(CPUReader.layout(cores: cores, levels: levels).map(\.name) == ["Efficiency", "Performance"])
    }

    @Test func clustersSplitTheCoreListInOrder() {
        let out = CPUReader.clusters([(name: "Efficiency", count: 2), (name: "Performance", count: 1)], [10, 30, 90])
        #expect(out[0].usage == 20)
        #expect(out[1].cores == [90])
        #expect(CPUReader.clusters([], [10, 30]).map(\.name) == ["CPU"])
    }

    // MARK: Memory

    @Test func usedIsAppPlusWiredPlusCompressed() {
        let pages = MemoryReader.Pages(internalPages: 1000, purgeable: 100, wired: 200, compressed: 50, external: 300)
        let memory = MemoryReader.split(pages, pageSize: 16384, total: .max, pressure: .normal)
        #expect(memory.appBytes == 900 * 16384)
        #expect(memory.usedBytes == (900 + 200 + 50) * 16384)
        #expect(memory.cachedBytes == 400 * 16384)
    }

    @Test func usedNeverExceedsInstalledMemory() {
        let memory = MemoryReader.split(MemoryReader.Pages(internalPages: 10), pageSize: 16384, total: 1024, pressure: .normal)
        #expect(memory.usedBytes == 1024)
    }

    @Test func pressureLevelsFollowTheKernel() {
        #expect(MemoryReader.pressure(1) == .normal)
        #expect(MemoryReader.pressure(2) == .warning)
        #expect(MemoryReader.pressure(4) == .critical)
        #expect(MemoryReader.pressure(0) == .normal)
    }

    // MARK: Processes

    private func process(_ pid: Int32, _ cpu: Double, _ memory: UInt64) -> RunningProcess {
        RunningProcess(pid: pid, name: "", cpu: cpu, memoryBytes: memory, powerWatts: 0)
    }

    @Test func keepsTheBusiestAndTheLargestOnce() {
        let all = [process(1, 90, 10), process(2, 1, 9_000), process(3, 50, 20), process(4, 0.5, 30)]
        #expect(ProcessReader.top(all, keep: 1).map(\.pid) == [1, 2])
        #expect(ProcessReader.top([process(1, 90, 9_000), process(2, 1, 10)], keep: 1).count == 1)
    }

    @Test func thisProcessIsVisibleToItself() {
        #expect(ProcessReader.pids().contains(getpid()))
    }

    // MARK: SMC

    @Test func decodesTheTypesAppleSiliconUses() {
        let float = withUnsafeBytes(of: Float(999).bitPattern.littleEndian, Array.init)
        #expect(SMC.decode(kind: "flt ", size: 4, bytes: float) == 999)
        #expect(SMC.decode(kind: "ui8 ", size: 1, bytes: [5]) == 5)
        #expect(SMC.decode(kind: "ui16", size: 2, bytes: [0x96, 0x00]) == 38400)
        #expect(SMC.decode(kind: "sp78", size: 2, bytes: [0x2C, 0x80]) == 44.5)
        #expect(SMC.decode(kind: "fpe2", size: 2, bytes: [0x0F, 0xA0]) == 1000)
    }

    @Test func refusesUnknownOrShortValues() {
        #expect(SMC.decode(kind: "ch8*", size: 4, bytes: [1, 2, 3, 4]) == nil)
        #expect(SMC.decode(kind: "flt ", size: 2, bytes: [0, 0]) == nil)
        #expect(SMC.decode(kind: "ui32", size: 4, bytes: [1, 2]) == nil)
    }

    @Test func keyCodesRoundTrip() {
        #expect(SMC.code("F0Ac") == 0x4630_4163)
        #expect(SMC.name(0x4630_4163) == "F0Ac")
        #expect(SMC.code("TOOLONG") == nil)
    }

    @Test func fanPercentIsAShareOfTheMaximum() {
        #expect(FanReader.percent(1000, 4900).rounded() == 20)
        #expect(FanReader.percent(5000, 4900) == 100)
        #expect(FanReader.percent(1000, 0) == 0)
    }

    // MARK: Thermal

    private func fixtureKeys() throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: "Fixtures/smc-temperature-keys-mac-mini-m6", withExtension: "txt"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
            .map(String.init).filter { !$0.hasPrefix("#") && $0.utf8.count == 4 }
    }

    @Test func classifiesTheMacMiniM6KeySet() throws {
        let keys = try fixtureKeys()
        #expect(keys.count == 148)
        func count(_ family: ThermalReader.Family) -> Int { keys.filter { ThermalReader.family($0) == family }.count }
        #expect(count(.cpuPerformance) == 21)
        #expect(count(.cpuEfficiency) == 9)
        #expect(count(.gpu) == 18)
        #expect(count(.soc) == 9)
        #expect(count(.ssd) == 3)
        // The M6 has no memory sensor; the panel must say so instead of guessing.
        #expect(count(.memory) == 0)
    }

    @Test func ignoresSensorsThePanelDoesNotShow() {
        for key in ["TMVR", "TCMb", "Ta0P", "TW0P", "TPD0", "TH1a"] {
            #expect(ThermalReader.family(key) == nil, "\(key)")
        }
        #expect(ThermalReader.family("Tm0p") == .memory)
    }

    @Test func summarizesByFamilyAndDropsImplausibleValues() {
        let readings: [(ThermalReader.Family, Double)] = [
            (.cpuPerformance, 60), (.cpuPerformance, 50), (.cpuEfficiency, 40), (.gpu, 0), (.gpu, 200), (.ssd, 44),
        ]
        let thermal = ThermalReader.summarize(readings, state: .nominal)
        #expect(thermal.cpuPerformance == Thermal.Stat(average: 55, max: 60))
        #expect(thermal.cpu == Thermal.Stat(average: 50, max: 60))
        #expect(thermal.gpu == nil)
        #expect(thermal.memory == nil)
        #expect(thermal.ssd?.max == 44)
    }

    @Test func hidNamesMapToCPUAndSSD() {
        #expect(ThermalReader.hidFamily("PMU tdie3") == .cpu)
        #expect(ThermalReader.hidFamily("PMU2 tdie10") == .cpu)
        #expect(ThermalReader.hidFamily("NAND CH0 temp") == .ssd)
        #expect(ThermalReader.hidFamily("PMU tcal") == nil)
    }

    @Test func peakForgetsReadingsOlderThanFiveMinutes() {
        var peak = ThermalReader.Peak()
        let start = Date()
        #expect(peak.push(90, at: start) == 90)
        #expect(peak.push(50, at: start.addingTimeInterval(60)) == 90)
        #expect(peak.push(55, at: start.addingTimeInterval(301)) == 55)
    }

    // MARK: Power

    @Test func channelsMapToComponents() {
        #expect(PowerReader.component("CPU Energy") == .cpu)
        #expect(PowerReader.component("EACC_CPU Energy") == .cpu)
        #expect(PowerReader.component("GPU Energy") == .gpu)
        #expect(PowerReader.component("ANE0") == .ane)
        #expect(PowerReader.component("DRAM0") == .dram)
        #expect(PowerReader.component("PCPU3") == nil)
        #expect(PowerReader.component("GPU0") == nil)
    }

    @Test func energyOverTimeIsWatts() {
        #expect(PowerReader.watts(2_000, unit: "mJ", seconds: 2) == 1)
        #expect(PowerReader.watts(500_000, unit: "uJ", seconds: 0.5) == 1)
        #expect(PowerReader.watts(1_000_000_000, unit: "nJ", seconds: 1) == 1)
        #expect(PowerReader.watts(-5, unit: "mJ", seconds: 1) == 0)
        #expect(PowerReader.watts(1, unit: "W", seconds: 1) == nil)
        #expect(PowerReader.watts(1, unit: "mJ", seconds: 0) == nil)
    }

    // MARK: SMART

    @Test func aHealthyLogIsNotFailing() throws {
        var log = [UInt8](repeating: 0, count: 512)
        log[1] = UInt8(317 & 0xFF)
        log[2] = UInt8(317 >> 8)
        log[3] = 100
        log[5] = 3
        let smart = try #require(SmartReader.parse(log))
        #expect(!smart.failing)
        #expect(smart.percentUsed == 3)
        #expect(abs((smart.celsius ?? 0) - 43.85) < 1e-9)
    }

    @Test func anyCriticalWarningBitFailsTheDrive() throws {
        var log = [UInt8](repeating: 0, count: 512)
        log[0] = 0b0000_0100
        let smart = try #require(SmartReader.parse(log))
        #expect(smart.failing)
        #expect(smart.criticalWarning == 4)
        #expect(smart.celsius == nil)
    }
}
