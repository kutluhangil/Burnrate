import Foundation
import IOKit

/// Temperatures, grouped by what the sensor sits on. Sensors are classified by SMC key prefix rather
/// than a per-chip table: tables go stale with every new chip, while the prefix families have held
/// from M1 to M6.
final class ThermalReader {
    enum Family: CaseIterable {
        case cpuPerformance, cpuEfficiency
        /// A CPU sensor that does not say which cluster (the HID fallback).
        case cpu
        case gpu, soc, ssd, memory
    }

    /// Looked up once: enumerating every SMC key takes tens of milliseconds.
    private let probes: [(Family, SMC.Probe)]
    private var peak = Peak()

    init(smc: SMC?) {
        probes = smc.map { smc in
            smc.keys().compactMap { key in
                guard let family = Self.family(key), let probe = smc.probe(key) else { return nil }
                return (family, probe)
            }
        } ?? []
    }

    func sample(smc: SMC?, now: Date = Date()) -> Thermal {
        let readings: [(Family, Double)] = if let smc, !probes.isEmpty {
            probes.compactMap { family, probe in smc.read(probe).map { (family, $0) } }
        } else {
            HIDSensors.temperatures().compactMap { name, celsius in Self.hidFamily(name).map { ($0, celsius) } }
        }
        var thermal = Self.summarize(readings, state: Self.state())
        let hottest = [thermal.cpu, thermal.gpu, thermal.soc, thermal.ssd].compactMap { $0?.max }.max()
        thermal.peak = hottest.map { peak.push($0, at: now) }
        return thermal
    }

    /// The family an SMC temperature key belongs to, or nil for sensors the panel does not show
    /// (ambient, regulators, wireless, ...).
    static func family(_ key: String) -> Family? {
        let c = Array(key.utf8)
        guard c.count == 4, c[0] == UInt8(ascii: "T") else { return nil }
        switch c[1] {
        case UInt8(ascii: "p"): return .cpuPerformance
        case UInt8(ascii: "e"): return .cpuEfficiency
        case UInt8(ascii: "g"): return .gpu
        case UInt8(ascii: "s"): return .soc
        case UInt8(ascii: "m"): return .memory
        case UInt8(ascii: "H") where c[2] == UInt8(ascii: "0"): return .ssd
        default: return nil
        }
    }

    /// The family of a HID temperature service, by its product name.
    static func hidFamily(_ name: String) -> Family? {
        if name.hasPrefix("PMU tdie") || name.hasPrefix("PMU2 tdie") { return .cpu }
        if name.hasPrefix("NAND") { return .ssd }
        return nil
    }

    /// Groups readings by family. Readings outside 1–150 °C are disconnected or not-yet-initialised
    /// sensors and are dropped first.
    static func summarize(_ readings: [(Family, Double)], state: ThermalState) -> Thermal {
        func of(_ families: Set<Family>) -> Thermal.Stat? {
            let values = readings.filter { families.contains($0.0) && (1...150).contains($0.1) }.map(\.1)
            guard let max = values.max() else { return nil }
            return Thermal.Stat(average: values.reduce(0, +) / Double(values.count), max: max)
        }
        return Thermal(cpu: of([.cpuPerformance, .cpuEfficiency, .cpu]), cpuPerformance: of([.cpuPerformance]),
                       cpuEfficiency: of([.cpuEfficiency]), gpu: of([.gpu]), soc: of([.soc]), ssd: of([.ssd]),
                       memory: of([.memory]), peak: nil, state: state)
    }

    static func state() -> ThermalState {
        switch ProcessInfo.processInfo.thermalState {
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        default: .nominal
        }
    }

    /// The hottest reading seen in the last five minutes; at most one entry per tick.
    struct Peak {
        static let window: TimeInterval = 5 * 60
        private var readings: [(at: Date, celsius: Double)] = []

        mutating func push(_ celsius: Double, at now: Date) -> Double {
            readings.removeAll { now.timeIntervalSince($0.at) > Self.window }
            readings.append((now, celsius))
            return readings.map(\.celsius).max() ?? celsius
        }
    }
}

/// Temperature sensors published through the HID event system: the fallback when AppleSMC cannot be
/// opened. Names look like `PMU tdie3` and `NAND CH0 temp`; values are degrees Celsius.
enum HIDSensors {
    private typealias ClientCreate = @convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?
    private typealias SetMatching = @convention(c) (UnsafeMutableRawPointer?, CFDictionary?) -> Int32
    private typealias CopyServices = @convention(c) (UnsafeMutableRawPointer?) -> Unmanaged<CFArray>?
    private typealias CopyProperty = @convention(c) (UnsafeRawPointer?, CFString?) -> Unmanaged<CFTypeRef>?
    private typealias CopyEvent = @convention(c) (UnsafeRawPointer?, Int64, Int32, Int64) -> UnsafeMutableRawPointer?
    private typealias FloatValue = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Double

    private static let temperatureEvent: Int64 = 15
    private static let temperatureField: Int32 = 15 << 16

    static func temperatures() -> [(name: String, celsius: Double)] {
        guard let create = PrivateSymbol.load("IOHIDEventSystemClientCreate", as: ClientCreate.self),
              let setMatching = PrivateSymbol.load("IOHIDEventSystemClientSetMatching", as: SetMatching.self),
              let copyServices = PrivateSymbol.load("IOHIDEventSystemClientCopyServices", as: CopyServices.self),
              let copyProperty = PrivateSymbol.load("IOHIDServiceClientCopyProperty", as: CopyProperty.self),
              let copyEvent = PrivateSymbol.load("IOHIDServiceClientCopyEvent", as: CopyEvent.self),
              let floatValue = PrivateSymbol.load("IOHIDEventGetFloatValue", as: FloatValue.self),
              let client = create(kCFAllocatorDefault) else { return [] }
        defer { Unmanaged<AnyObject>.fromOpaque(client).release() }
        let matching = ["PrimaryUsagePage": 0xFF00, "PrimaryUsage": 5] as CFDictionary
        _ = setMatching(client, matching)
        guard let services = copyServices(client)?.takeRetainedValue() as? [AnyObject] else { return [] }
        return services.compactMap { service in
            let pointer = UnsafeRawPointer(Unmanaged.passUnretained(service).toOpaque())
            guard let event = copyEvent(pointer, temperatureEvent, 0, 0) else { return nil }
            let celsius = floatValue(event, temperatureField)
            Unmanaged<AnyObject>.fromOpaque(event).release()
            let name = copyProperty(pointer, "Product" as CFString)?.takeRetainedValue() as? String
            return (name ?? "?", celsius)
        }
    }
}
