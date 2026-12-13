import Foundation
import MacMonitor

/// Words and numbers for the Mac section and the menu bar.
public enum MacText {
    /// Free space under this turns the disk tile red.
    static let lowDisk: UInt64 = 20 << 30

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    public static func degrees(_ celsius: Double) -> String { "\(Int(celsius.rounded()))°" }

    static func celsius(_ celsius: Double) -> String { "\(Int(celsius.rounded()))°C" }

    static func watts(_ watts: Double) -> String {
        watts < 10 ? String(format: "%.1f W", watts) : String(format: "%.0f W", watts)
    }

    static func load(_ load: [Double]) -> String { load.map { String(format: "%.1f", $0) }.joined(separator: " ") }

    static func bytes(_ bytes: UInt64) -> String {
        format(Int64(clamping: bytes), .memory)
    }

    /// Disk sizes in Finder's decimal units: a 2 TB drive reads 2 TB, not 1.8.
    static func diskBytes(_ bytes: UInt64) -> String {
        format(Int64(clamping: bytes), .file)
    }

    /// "34 KB": the arrows beside it already say it is per second.
    static func rate(_ bytesPerSec: Double) -> String {
        format(Int64(bytesPerSec.rounded()), .decimal)
    }

    /// Always digits: "0 KB", never "Zero KB".
    private static func format(_ count: Int64, _ style: ByteCountFormatter.CountStyle) -> String {
        let f = ByteCountFormatter()
        f.countStyle = style
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: count)
    }

    /// "M6" from "Apple M6".
    static func chipName(_ chip: String) -> String? {
        let name = chip.replacingOccurrences(of: "Apple ", with: "")
        return name.isEmpty ? nil : name
    }

    static func health(_ health: Health) -> String { "\(health.score) · \(grade(health.grade))" }

    static func grade(_ grade: Health.Grade) -> String {
        switch grade {
        case .excellent: L("Excellent")
        case .good: L("Good")
        case .fair: L("Fair")
        case .poor: L("Poor")
        }
    }

    static func healthNote(_ health: Health) -> String {
        let p = health.penalties
        let factors = [(L("CPU"), p.cpu), (L("Memory"), p.memory), (L("Disk"), p.disk),
                       (L("Temperature"), p.thermal), (L("Disk activity"), p.io)]
        let lost = factors
            .filter { $0.1 >= 1 }
            .map { "\($0.0) −\(Int($0.1.rounded()))" }
        return lost.isEmpty ? L("Health 100: nothing is under strain.") : L("Health: \(lost.joined(separator: ", "))")
    }

    static func pressure(_ pressure: Pressure) -> String {
        switch pressure {
        case .normal: L("normal")
        case .warning: L("warning")
        case .critical: L("critical")
        }
    }

    static func thermalState(_ state: ThermalState) -> String {
        switch state {
        case .nominal: L("normal")
        case .fair: L("warm")
        case .serious: L("hot")
        case .critical: L("throttling")
        }
    }
}
