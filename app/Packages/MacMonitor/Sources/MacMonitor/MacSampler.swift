import Foundation

/// Runs every reader once per tick. Not thread-safe: `MacMonitor` drives it from one actor.
final class MacSampler {
    private let cpu = CPUReader()
    private let diskIO = DiskIOReader()
    private let network = NetworkReader()
    private let processes = ProcessReader()
    /// Nil when AppleSMC cannot be opened; temperatures then come from HID.
    private let smc = SMC()
    private let thermal: ThermalReader
    private let power = PowerReader()
    private let smart = SmartReader()
    private let machine = Machine(chip: Sysctl.string("machdep.cpu.brand_string") ?? "",
                                  osVersion: Sysctl.string("kern.osproductversion") ?? "")

    init() {
        thermal = ThermalReader(smc: smc)
    }

    func sample(withProcesses: Bool) -> MacSnapshot {
        let now = Date()
        let cpu = cpu.sample()
        let memory = MemoryReader.sample()
        let volumes = Volumes.read()
        let diskIO = diskIO.sample()
        let thermal = thermal.sample(smc: smc, now: now)
        let smart = smart.sample(now: now)
        let health = Health.score(Health.Inputs(
            cpuPercent: cpu?.usage,
            memoryPercent: memory?.usedPercent,
            pressure: memory?.pressure,
            diskPercent: volumes.first { $0.startup }?.usedPercent,
            cpuCelsius: thermal.cpu?.max,
            ioMBPerSec: diskIO.map { ($0.readBytesPerSec + $0.writeBytesPerSec) / 1e6 },
            smartFailing: smart?.failing ?? false
        ))
        return MacSnapshot(takenAt: now, machine: machine, cpu: cpu, memory: memory, volumes: volumes, diskIO: diskIO,
                           network: network.sample(), processes: withProcesses ? processes.sample() : [],
                           thermal: thermal, fans: smc.map(FanReader.fans) ?? [], power: power.sample(smc: smc, now: now),
                           gpuUsage: GPUReader.usage(), smart: smart, health: health)
    }
}

/// Owns the sampler off the main thread.
private actor SamplerActor {
    private var sampler: MacSampler?

    func sample(withProcesses: Bool) -> MacSnapshot {
        let sampler = self.sampler ?? MacSampler()
        self.sampler = sampler
        return sampler.sample(withProcesses: withProcesses)
    }
}

/// The latest Mac reading, sampled only while something on screen wants it: every second with the
/// dashboard open, every 2 s with the panel open, every 10 s when only the menu bar shows a
/// temperature, and not at all otherwise.
@MainActor @Observable
public final class MacMonitor {
    public enum Demand: Hashable, Sendable {
        case menuBar, panel, dashboard

        var interval: Duration {
            switch self {
            case .dashboard: .seconds(1)
            case .panel: .seconds(2)
            case .menuBar: .seconds(10)
            }
        }
    }

    /// How many CPU readings `cpuHistory` keeps for the panel's activity strip.
    public static let historyLength = 30

    public private(set) var snapshot: MacSnapshot?
    /// Recent CPU usage, oldest first.
    public private(set) var cpuHistory: [Double] = []

    @ObservationIgnored private var demands: Set<Demand> = []
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let sampler: SamplerActor?

    public init() {
        sampler = SamplerActor()
    }

    /// A monitor that never samples and always shows `snapshot` (snapshot tests, previews).
    public init(preview snapshot: MacSnapshot, cpuHistory: [Double] = []) {
        sampler = nil
        self.snapshot = snapshot
        self.cpuHistory = cpuHistory
    }

    public func want(_ demand: Demand, _ on: Bool) {
        let before = demands
        if on { demands.insert(demand) } else { demands.remove(demand) }
        if demands != before { restart() }
    }

    private func restart() {
        loop?.cancel()
        loop = nil
        guard let sampler, let interval = demands.map(\.interval).min() else { return }
        let processes = demands.contains(.dashboard)
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let snapshot = await sampler.sample(withProcesses: processes)
                guard !Task.isCancelled else { return }
                self?.record(snapshot)
                try? await Task.sleep(for: interval, tolerance: interval / 5)
            }
        }
    }

    private func record(_ snapshot: MacSnapshot) {
        self.snapshot = snapshot
        if let usage = snapshot.cpu?.usage {
            cpuHistory.append(usage)
            if cpuHistory.count > Self.historyLength { cpuHistory.removeFirst(cpuHistory.count - Self.historyLength) }
        }
    }
}
