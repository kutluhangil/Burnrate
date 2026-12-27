import Foundation

public struct CPU: Codable, Sendable, Equatable {
    /// Busy share across every core, 0–100.
    public var usage: Double
    public var clusters: [Cluster]
    /// 1, 5 and 15 minute load averages.
    public var load: [Double]
    public var uptime: TimeInterval

    /// One core cluster, e.g. the six Efficiency cores.
    public struct Cluster: Codable, Sendable, Equatable {
        /// Apple's own name from `hw.perflevelN.name` ("Efficiency", "Performance", "Super").
        public var name: String
        /// Busy share across the cluster, 0–100.
        public var usage: Double
        /// Busy share per core, 0–100, in logical CPU order.
        public var cores: [Double]
    }
}

/// The kernel's memory pressure level.
public enum Pressure: String, Codable, Sendable {
    case normal, warning, critical
}

/// Memory as Activity Monitor counts it.
public struct Memory: Codable, Sendable, Equatable {
    public var totalBytes: UInt64
    /// App memory + wired + compressed: Activity Monitor's "Memory Used".
    public var usedBytes: UInt64
    public var appBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    /// File cache the system gives back on demand.
    public var cachedBytes: UInt64
    public var swapUsedBytes: UInt64
    public var swapTotalBytes: UInt64
    public var pressure: Pressure

    public var usedPercent: Double { Double(usedBytes) * 100 / Double(max(totalBytes, 1)) }
}
