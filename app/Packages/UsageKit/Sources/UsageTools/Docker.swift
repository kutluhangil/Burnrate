import Foundation
import UsageCore

/// What `burnrate-core docker` prints (docs/API.md): Docker's containers, Compose projects and disk
/// use, read with read-only docker commands.
public struct DockerReport: Decodable, Sendable, Equatable {
    public let readAt: Date
    /// "running", "not_running" or "not_installed".
    public let state: String
    public let serverVersion: String?
    public let containers: [Container]
    public let projects: [Project]
    public let disk: [DiskUsage]

    public var isRunning: Bool { state == "running" }
    public var running: Int { containers.filter { $0.state == "running" }.count }
    public var unhealthy: Int { containers.filter { $0.health == "unhealthy" }.count }
    /// CPU summed over running containers, as a share of one core; nil when docker stats did not answer.
    public var cpuPercent: Double? {
        let values = containers.compactMap(\.cpuPercent)
        return values.isEmpty ? nil : values.reduce(0, +)
    }
    public var memoryBytes: UInt64? {
        let values = containers.compactMap(\.memoryBytes)
        return values.isEmpty ? nil : values.reduce(0, +)
    }
    public var diskBytes: UInt64 { disk.reduce(0) { $0 + $1.sizeBytes } }

    public struct Container: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let image: String
        public let state: String
        public let status: String
        /// "healthy", "unhealthy", "starting"; nil without a health check.
        public let health: String?
        public let composeProject: String?
        public let ports: String?
        public let cpuPercent: Double?
        public let memoryBytes: UInt64?
        public let memoryLimitBytes: UInt64?
    }

    /// Containers of one Compose project; the name is "" for containers outside Compose.
    public struct Project: Decodable, Sendable, Equatable {
        public let name: String
        public let containers: Int
        public let running: Int
        public let unhealthy: Int
    }

    public struct DiskUsage: Decodable, Sendable, Equatable {
        public let kind: String
        public let total: Int
        public let active: Int
        public let sizeBytes: UInt64
        public let reclaimableBytes: UInt64
    }

    /// Runs the core once with `docker` and decodes what it prints; nil when it fails.
    public static func read(core: URL) async -> DockerReport? {
        await Task.detached {
            let p = Process()
            p.executableURL = core
            p.arguments = ["docker"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { return nil }
            return try? Snapshot.decoder().decode(DockerReport.self, from: data)
        }.value
    }
}
