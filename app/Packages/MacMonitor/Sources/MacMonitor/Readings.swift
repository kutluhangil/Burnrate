import Foundation

/// Everything one tick reads. A reader that fails leaves its field empty; the rest still arrive.
/// An unreadable sensor is missing, never estimated.
public struct MacSnapshot: Codable, Sendable, Equatable {
    public var takenAt: Date
    public var machine: Machine
    public var cpu: CPU?
    public var memory: Memory?
    public var volumes: [Volume]
    public var diskIO: DiskIO?
    public var network: Network?
    /// Empty when the tick skipped processes (nothing on screen shows them).
    public var processes: [RunningProcess]
    public var thermal: Thermal
    /// Empty on fanless Macs.
    public var fans: [Fan]
    public var power: Power
    public var gpuUsage: Double?
    /// The startup volume's NVMe drive; nil when it does not answer SMART queries.
    public var smart: Smart?
    public var health: Health

    /// The startup disk.
    public var startup: Volume? { volumes.first { $0.startup } }
}

/// What this Mac is. Read once.
public struct Machine: Codable, Sendable, Equatable {
    /// "Apple M6".
    public var chip: String
    /// "27.2".
    public var osVersion: String
}

public struct Volume: Codable, Sendable, Equatable {
    public var mountPoint: String
    /// The mount point's last component; nil for the startup disk, which the UI names.
    public var name: String?
    public var fileSystem: String
    public var startup: Bool
    public var totalBytes: UInt64
    /// Free space as Finder counts it: what a new file can use (statfs `f_bavail`), and on the
    /// startup disk also the purgeable space macOS clears when asked ("available for important usage").
    public var availableBytes: UInt64

    public var usedPercent: Double { 100 - Double(availableBytes) * 100 / Double(max(totalBytes, 1)) }
}

public struct DiskIO: Codable, Sendable, Equatable {
    public var readBytesPerSec: Double
    public var writeBytesPerSec: Double
}

public struct Network: Codable, Sendable, Equatable {
    public var downBytesPerSec: Double
    public var upBytesPerSec: Double
}

public struct RunningProcess: Codable, Sendable, Equatable {
    public var pid: Int32
    public var name: String
    /// Share of one core, like Activity Monitor: a busy two-thread process reads 200.
    public var cpu: Double
    /// Physical footprint: Activity Monitor's "Memory" column.
    public var memoryBytes: UInt64
    public var powerWatts: Double

    public init(pid: Int32, name: String, cpu: Double, memoryBytes: UInt64, powerWatts: Double) {
        self.pid = pid
        self.name = name
        self.cpu = cpu
        self.memoryBytes = memoryBytes
        self.powerWatts = powerWatts
    }
}

/// `ProcessInfo.thermalState`: how hard macOS is throttling.
public enum ThermalState: String, Codable, Sendable {
    case nominal, fair, serious, critical
}

public struct Thermal: Codable, Sendable, Equatable {
    /// Both CPU clusters together.
    public var cpu: Stat?
    public var cpuPerformance: Stat?
    public var cpuEfficiency: Stat?
    public var gpu: Stat?
    public var soc: Stat?
    public var ssd: Stat?
    /// Nil on Macs with no memory sensor (the M6 has none); never estimated.
    public var memory: Stat?
    /// Hottest sensor over the last five minutes.
    public var peak: Double?
    public var state: ThermalState

    public struct Stat: Codable, Sendable, Equatable {
        public var average: Double
        public var max: Double
    }
}

public struct Fan: Codable, Sendable, Equatable {
    public var index: Int
    public var rpm: Double
    public var minRPM: Double
    public var maxRPM: Double
    /// Current speed as a share of the maximum.
    public var percent: Double
}

public struct Power: Codable, Sendable, Equatable {
    /// Everything the Mac draws (SMC `PSTR`).
    public var systemWatts: Double?
    /// Nil until IOReport has two samples to compare.
    public var cpuWatts: Double?
    public var gpuWatts: Double?
    public var aneWatts: Double?
    public var dramWatts: Double?
}

public struct Smart: Codable, Sendable, Equatable {
    /// Any NVMe critical-warning bit set: spare below threshold, over temperature, reliability
    /// degraded, read-only, or backup failed.
    public var failing: Bool
    public var criticalWarning: UInt8
    /// Share of rated endurance used. Can pass 100.
    public var percentUsed: UInt8
    public var celsius: Double?
    /// The drive's own name, e.g. "APPLE SSD AP0256Z" or "Seagate Game Drive ZP2000GP300001".
    public var name: String?
    /// True for the Mac's own SSD, false for an external enclosure; nil when the drive does not say.
    public var builtIn: Bool?
}

/// Bytes per second between two readings of a cumulative counter. A counter that went backwards
/// (driver reset, interface replaced) reads 0 for that interval.
func rate(_ before: UInt64, _ after: UInt64, seconds: Double) -> Double {
    guard seconds > 0, after >= before else { return 0 }
    return Double(after - before) / seconds
}
