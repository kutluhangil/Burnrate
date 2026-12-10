import Foundation

/// One 0–100 score for "is this Mac fine right now". Each factor costs up to its weight, rising
/// linearly from where it starts to matter to where it is bad. A factor with no reading costs nothing.
public struct Health: Codable, Sendable, Equatable {
    public var score: Int
    public var grade: Grade
    public var penalties: Penalties

    public enum Grade: String, Codable, Sendable {
        case excellent, good, fair, poor
    }

    /// Points lost per factor.
    public struct Penalties: Codable, Sendable, Equatable {
        public var cpu = 0.0
        public var memory = 0.0
        public var disk = 0.0
        public var thermal = 0.0
        public var io = 0.0

        var total: Double { cpu + memory + disk + thermal + io }
    }

    struct Inputs {
        var cpuPercent: Double?
        var memoryPercent: Double?
        var pressure: Pressure?
        /// Used share of the startup volume.
        var diskPercent: Double?
        /// The CPU sensors' average, °C.
        var cpuCelsius: Double?
        /// Read + write, MB/s.
        var ioMBPerSec: Double?
        var smartFailing = false
    }

    /// A failing drive is never better than Poor.
    static let smartFailingCap = 44

    static func score(_ inputs: Inputs) -> Health {
        let memoryWeight = 25.0
        let pressureFloor: Double = switch inputs.pressure {
        case .critical: memoryWeight
        case .warning: memoryWeight / 2
        default: 0
        }
        let penalties = Penalties(
            cpu: cost(30, inputs.cpuPercent, starts: 50, bad: 95),
            memory: max(cost(memoryWeight, inputs.memoryPercent, starts: 70, bad: 95), pressureFloor),
            disk: cost(20, inputs.diskPercent, starts: 80, bad: 95),
            thermal: cost(15, inputs.cpuCelsius, starts: 65, bad: 90),
            io: cost(10, inputs.ioMBPerSec, starts: 50, bad: 200)
        )
        var score = Int(min(max((100 - penalties.total).rounded(), 0), 100))
        if inputs.smartFailing { score = min(score, smartFailingCap) }
        return Health(score: score, grade: grade(score), penalties: penalties)
    }

    static func grade(_ score: Int) -> Grade {
        switch score {
        case 85...: .excellent
        case 65...: .good
        case 45...: .fair
        default: .poor
        }
    }

    private static func cost(_ weight: Double, _ value: Double?, starts: Double, bad: Double) -> Double {
        guard let value else { return 0 }
        return weight * min(max((value - starts) / (bad - starts), 0), 1)
    }
}
