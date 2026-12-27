import Foundation
import IOKit
import MacVitals

/// Read-only access to the System Management Controller (AppleSMC). The SMC holds the Mac's
/// temperature, fan and power sensors as four-character keys (`Tp05`, `F0Ac`, `PSTR`). Reading
/// needs no privilege; nothing here writes.
final class SMC {
    /// A key with its type and size already known, so later reads take one call instead of two.
    struct Probe {
        let key: String
        fileprivate let code: UInt32
        fileprivate let size: UInt32
        fileprivate let kind: UInt32
    }

    private let connection: io_connect_t

    /// Opens AppleSMC, preferring the `AppleSMCKeysEndpoint` service Apple Silicon exposes.
    init?() {
        let connection: io_connect_t? = IOKitHelper.withServices("AppleSMC") { services in
            guard let chosen = services.first(where: { IOKitHelper.name($0) == "AppleSMCKeysEndpoint" }) ?? services.first
            else { return nil }
            var connection: io_connect_t = 0
            return IOServiceOpen(chosen, mach_task_self_, 0, &connection) == KERN_SUCCESS ? connection : nil
        }
        guard let connection else { return nil }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    /// Every key the SMC publishes. Roughly two thousand on Apple Silicon; enumerate once.
    func keys() -> [String] {
        guard let count = read("#KEY") else { return [] }
        return (0..<UInt32(count)).compactMap { index in
            var input = Param()
            input.command = Param.keyAtIndex
            input.index = index
            return call(input).map { Self.name($0.key) }
        }
    }

    func probe(_ key: String) -> Probe? {
        guard let code = Self.code(key) else { return nil }
        var input = Param()
        input.key = code
        input.command = Param.keyInfo
        guard let output = call(input) else { return nil }
        return Probe(key: key, code: code, size: output.infoSize, kind: output.infoKind)
    }

    func read(_ probe: Probe) -> Double? {
        var input = Param()
        input.key = probe.code
        input.command = Param.readKey
        input.infoSize = probe.size
        guard let output = call(input) else { return nil }
        return Self.decode(kind: Self.name(probe.kind), size: Int(probe.size), bytes: output.data)
    }

    /// Reads and decodes one key. Nil when the key is absent or its type is not numeric.
    func read(_ key: String) -> Double? {
        probe(key).flatMap(read)
    }

    private func call(_ input: Param) -> Param? {
        var output = Param()
        var size = Param.size
        let status = input.bytes.withUnsafeBytes { inRaw in
            output.bytes.withUnsafeMutableBytes { outRaw in
                IOConnectCallStructMethod(connection, Param.handleEvent, inRaw.baseAddress, Param.size,
                                          outRaw.baseAddress, &size)
            }
        }
        return status == KERN_SUCCESS && output.result == 0 ? output : nil
    }

    /// Decodes the numeric SMC types seen on Apple Silicon and older Macs.
    static func decode(kind: String, size: Int, bytes: [UInt8]) -> Double? {
        func be(_ n: Int) -> UInt64? {
            guard bytes.count >= n else { return nil }
            return bytes.prefix(n).reduce(0) { $0 << 8 | UInt64($1) }
        }
        switch kind {
        case "flt " where size == 4 && bytes.count >= 4:
            return Double(Float(bitPattern: UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24))
        case "ui8 ": return be(1).map { Double($0) }
        case "ui16": return be(2).map { Double($0) }
        case "ui32": return be(4).map { Double($0) }
        case "sp78": return be(2).map { Double(Int16(bitPattern: UInt16($0))) / 256 }
        case "fpe2": return be(2).map { Double($0) / 4 }
        default: return nil
        }
    }

    static func code(_ key: String) -> UInt32? {
        let bytes = Array(key.utf8)
        guard bytes.count == 4 else { return nil }
        return bytes.reduce(0) { $0 << 8 | UInt32($1) }
    }

    static func name(_ code: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, encoding: .ascii) ?? ""
    }
}

/// The kernel's `SMCParamStruct`, kept as its exact 80 bytes so no Swift layout rule can shift a field.
private struct Param {
    static let size = 80
    static let handleEvent: UInt32 = 2
    static let readKey: UInt8 = 5
    static let keyAtIndex: UInt8 = 8
    static let keyInfo: UInt8 = 9

    var bytes = [UInt8](repeating: 0, count: size)

    var key: UInt32 { get { u32(0) } set { set(newValue, at: 0) } }
    var infoSize: UInt32 { get { u32(28) } set { set(newValue, at: 28) } }
    var infoKind: UInt32 { u32(32) }
    var result: UInt8 { bytes[40] }
    var command: UInt8 { get { bytes[42] } set { bytes[42] = newValue } }
    var index: UInt32 { get { u32(44) } set { set(newValue, at: 44) } }
    var data: [UInt8] { Array(bytes[48..<80]) }

    private func u32(_ offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
    }

    private mutating func set(_ value: UInt32, at offset: Int) {
        bytes.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }
}

/// Fan speeds from the SMC. Read-only: Burnrate never controls fans.
enum FanReader {
    /// Every fan the SMC reports. Empty on fanless Macs.
    static func fans(_ smc: SMC) -> [Fan] {
        let count = min(Int(smc.read("FNum") ?? 0), 10)
        return (0..<count).compactMap { index in
            func read(_ suffix: String) -> Double? { smc.read("F\(index)\(suffix)") }
            guard let rpm = read("Ac") else { return nil }
            let maxRPM = read("Mx") ?? 0
            return Fan(index: index, rpm: rpm, minRPM: read("Mn") ?? 0, maxRPM: maxRPM, percent: percent(rpm, maxRPM))
        }
    }

    static func percent(_ rpm: Double, _ maxRPM: Double) -> Double {
        maxRPM > 0 ? min(max(rpm / maxRPM * 100, 0), 100) : 0
    }
}
