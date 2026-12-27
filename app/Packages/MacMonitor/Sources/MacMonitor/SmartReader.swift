import Foundation
import IOKit
import MacVitals

/// NVMe SMART health of the drive holding the startup volume, internal or an external NVMe enclosure,
/// through Apple's `NVMeSMARTLib` plug-in (the way Stats reads it, MIT). Read-only: only the SMART log
/// page is requested, once a minute. A startup drive that does not answer (USB, SATA) gives nil, never
/// another drive's reading.
final class SmartReader {
    /// SMART data changes slowly and the plug-in is not free to load.
    static let refresh: TimeInterval = 60

    private var last: (at: Date, smart: Smart?)?

    func sample(now: Date = Date()) -> Smart? {
        if let last, now.timeIntervalSince(last.at) < Self.refresh { return last.smart }
        let smart = Self.startupDrive().flatMap { drive in
            defer { IOObjectRelease(drive) }
            return Self.read(drive).map { smart in
                var smart = smart
                let device = IOKitHelper.property(drive, "Device Characteristics") as? NSDictionary
                let link = IOKitHelper.property(drive, "Protocol Characteristics") as? NSDictionary
                smart.name = (device?["Product Name"] as? String)?.trimmingCharacters(in: .whitespaces)
                smart.builtIn = (link?["Physical Interconnect Location"] as? String).map { $0 == "Internal" }
                return smart
            }
        }
        last = (now, smart)
        return smart
    }

    /// The NVMe block device under "/": the startup volume's BSD media, walked up the service plane
    /// through the APFS container to the physical store and its drive.
    static func startupDrive() -> io_registry_entry_t? {
        var fs = statfs()
        guard statfs("/", &fs) == 0 else { return nil }
        let from = withUnsafeBytes(of: fs.f_mntfromname) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) ?? "" }
        let bsd = from.hasPrefix("/dev/") ? String(from.dropFirst(5)) : from
        guard !bsd.isEmpty else { return nil }
        var entry = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
        for _ in 0..<32 where entry != 0 {
            if IOKitHelper.property(entry, "NVMe SMART Capable") != nil { return entry }
            var parent: io_registry_entry_t = 0
            let status = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
            IOObjectRelease(entry)
            entry = status == KERN_SUCCESS ? parent : 0
        }
        if entry != 0 { IOObjectRelease(entry) }
        return nil
    }

    /// Decodes the 512-byte NVMe SMART / Health log page (NVMe base spec, log id 02h).
    static func parse(_ log: [UInt8]) -> Smart? {
        guard log.count >= 6 else { return nil }
        let kelvin = UInt16(log[1]) | UInt16(log[2]) << 8
        return Smart(failing: log[0] != 0, criticalWarning: log[0], percentUsed: log[5],
                     celsius: kelvin > 0 ? Double(kelvin) - 273.15 : nil)
    }

    // `kIONVMeSMARTUserClientTypeID`, `kIONVMeSMARTInterfaceID` and `kIOCFPlugInInterfaceID`; constant UUIDs are interned.
    private static var userClient: CFUUID {
        uuid(0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F, 0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F)
    }
    private static var smartInterface: CFUUID {
        uuid(0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF, 0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6)
    }
    private static var plugInInterface: CFUUID {
        uuid(0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4, 0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F)
    }

    // swiftlint:disable:next function_parameter_count
    private static func uuid(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8, _ b4: UInt8, _ b5: UInt8, _ b6: UInt8, _ b7: UInt8,
                             _ b8: UInt8, _ b9: UInt8, _ b10: UInt8, _ b11: UInt8, _ b12: UInt8, _ b13: UInt8, _ b14: UInt8,
                             _ b15: UInt8) -> CFUUID {
        CFUUIDGetConstantUUIDWithBytes(kCFAllocatorDefault, b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15)
    }

    private typealias QueryInterface = @convention(c) (UnsafeMutableRawPointer?, CFUUIDBytes,
                                                       UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> HRESULT
    private typealias Release = @convention(c) (UnsafeMutableRawPointer?) -> UInt32
    private typealias ReadData = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> kern_return_t

    /// `IONVMeSMARTInterface` is `IUNKNOWN_C_GUTS` (reserved, QueryInterface, AddRef, Release), two
    /// `UInt16`s padded to 8, then `SMARTReadData`: its pointer sits at byte 40.
    private static let releaseOffset = 24
    private static let readDataOffset = 40

    private static func read(_ service: io_object_t) -> Smart? {
        var plugin: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?
        var score: Int32 = 0
        guard IOCreatePlugInInterfaceForService(service, userClient, plugInInterface, &plugin, &score) == KERN_SUCCESS,
              let plugin, let vtable = plugin.pointee else { return nil }
        defer { IODestroyPlugInInterface(plugin) }
        var interface: UnsafeMutableRawPointer?
        let query = unsafeBitCast(vtable.pointee.QueryInterface, to: QueryInterface.self)
        guard query(UnsafeMutableRawPointer(plugin), CFUUIDGetUUIDBytes(smartInterface), &interface) == S_OK,
              let interface else { return nil }
        let table = interface.load(as: UnsafeMutableRawPointer.self)
        defer { _ = table.load(fromByteOffset: releaseOffset, as: Release.self)(interface) }
        var log = [UInt8](repeating: 0, count: 512)
        let status = log.withUnsafeMutableBytes { table.load(fromByteOffset: readDataOffset, as: ReadData.self)(interface, $0.baseAddress) }
        return status == KERN_SUCCESS ? parse(log) : nil
    }
}
