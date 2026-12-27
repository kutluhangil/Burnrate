import Foundation
import MacMonitor
import UsageCore
import UsageTools

/// A problem on this Mac worth a notification: a hot CPU, a nearly full startup disk, critical
/// memory pressure or an unhealthy container.
public struct SystemAlert: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case hotCPU, lowDisk, memory, container }

    /// Stable per problem: the kind, plus the container name for containers.
    public let id: String
    public let kind: Kind
    public let title: String
    public let body: String
}

public enum SystemAlerts {
    public static let hotCelsius = 90.0
    /// The same alert fires again at most this often.
    public static let repeatAfter: TimeInterval = 30 * 60

    public static func mac(_ s: MacSnapshot) -> [SystemAlert] {
        var alerts: [SystemAlert] = []
        if let hot = s.thermal.cpu?.max, hot > hotCelsius {
            alerts.append(SystemAlert(id: "hotCPU", kind: .hotCPU, title: L("CPU at \(MacText.degrees(hot))"),
                                      body: L("Above \(Int(hotCelsius))° C. macOS slows the CPU down when it stays this hot.")))
        }
        if let disk = s.startup, disk.availableBytes < MacText.lowDisk {
            alerts.append(SystemAlert(id: "lowDisk", kind: .lowDisk, title: L("Startup disk almost full"),
                                      body: L("\(MacText.diskBytes(disk.availableBytes)) free on \(disk.mountPoint).")))
        }
        if s.memory?.pressure == .critical {
            alerts.append(SystemAlert(id: "memory", kind: .memory, title: L("Memory pressure is critical"),
                                      body: L("Apps are being slowed down to free memory. Quitting a large app helps.")))
        }
        return alerts
    }

    public static func docker(_ report: DockerReport) -> [SystemAlert] {
        report.containers.filter { $0.health == "unhealthy" }.map { c in
            SystemAlert(id: "container:\(c.name)", kind: .container, title: L("\(c.name) is unhealthy"),
                        body: c.composeProject.map { L("Docker · \($0) · \(c.status)") } ?? L("Docker · \(c.status)"))
        }
    }
}

/// Remembers when each alert last fired, in UserDefaults, so an alert repeats at most every 30 minutes
/// while its problem lasts, across launches too.
public struct AlertThrottle {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// True, and remembers `now`, when the alert has not fired in the last 30 minutes.
    public func shouldFire(_ alert: SystemAlert, now: Date = .now) -> Bool {
        let key = "systemAlert.\(alert.id)"
        let last = defaults.double(forKey: key)
        guard last == 0 || now.timeIntervalSince1970 - last >= SystemAlerts.repeatAfter else { return false }
        defaults.set(now.timeIntervalSince1970, forKey: key)
        return true
    }
}
