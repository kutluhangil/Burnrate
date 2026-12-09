import Darwin
import Foundation
import IOKit

/// The small slice of IOKit, sysctl and dlsym the readers share.
enum IOKitHelper {
    /// Every service matching an IOKit class name. The caller releases each with `IOObjectRelease`.
    static func services(_ className: String) -> [io_object_t] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }
        return objects(in: iterator)
    }

    /// The children of a registry entry in the given plane.
    static func children(of entry: io_registry_entry_t, plane: String) -> [io_object_t] {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(entry, plane, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        return objects(in: iterator)
    }

    private static func objects(in iterator: io_iterator_t) -> [io_object_t] {
        var out: [io_object_t] = []
        while case let object = IOIteratorNext(iterator), object != 0 {
            out.append(object)
        }
        return out
    }

    /// Runs `body` over each matching service and releases them all.
    static func withServices<T>(_ className: String, _ body: ([io_object_t]) -> T) -> T {
        let found = services(className)
        defer { found.forEach { IOObjectRelease($0) } }
        return body(found)
    }

    static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    /// The registry entry's name, e.g. "AppleSMCKeysEndpoint".
    static func name(_ entry: io_registry_entry_t) -> String {
        var buffer = [CChar](repeating: 0, count: 128)
        let status = buffer.withUnsafeMutableBufferPointer { raw in
            raw.baseAddress!.withMemoryRebound(to: io_name_t.self, capacity: 1) { IORegistryEntryGetName(entry, $0) }
        }
        return status == KERN_SUCCESS ? string(buffer) : ""
    }

    /// A NUL-terminated C string buffer as text.
    static func string(_ buffer: [CChar]) -> String {
        String(bytes: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, encoding: .utf8) ?? ""
    }

    /// A number from a dictionary property, e.g. `Statistics["Bytes (Read)"]`.
    static func int(_ dictionary: Any?, _ key: String) -> Int64? {
        ((dictionary as? NSDictionary)?[key] as? NSNumber)?.int64Value
    }

    /// An integer from a device-tree property: a number, or little-endian bytes.
    static func integer(_ value: Any?) -> Int64? {
        if let n = value as? NSNumber { return n.int64Value }
        guard let data = value as? Data, !data.isEmpty, data.count <= 8 else { return nil }
        return data.reversed().reduce(Int64(0)) { $0 << 8 | Int64($1) }
    }

    /// Text from a device-tree property: a string, or NUL-padded bytes.
    static func text(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        guard let data = value as? Data else { return nil }
        return String(bytes: data.prefix { $0 != 0 }, encoding: .utf8)
    }
}

enum Sysctl {
    static func value<T>(_ name: String, as _: T.Type = T.self) -> T? {
        var size = MemoryLayout<T>.size
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<T>.alignment)
        defer { pointer.deallocate() }
        guard sysctlbyname(name, pointer, &size, nil, 0) == 0, size == MemoryLayout<T>.size else { return nil }
        return pointer.load(as: T.self)
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return IOKitHelper.string(buffer)
    }

    /// Raw bytes for a MIB, e.g. the interface list.
    static func bytes(_ mib: [Int32]) -> [UInt8]? {
        var mib = mib
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &size, nil, 0) == 0 else { return nil }
        return Array(buffer.prefix(size))
    }
}

/// Private symbols looked up at run time, so a macOS without them only loses that reading.
enum PrivateSymbol {
    static func load<T>(_ name: String, from library: String? = nil, as _: T.Type) -> T? {
        let handle = library.map { dlopen($0, RTLD_LAZY) } ?? UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let handle, let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: T.self)
    }
}

/// The host port, taken once: each `mach_host_self()` call adds a send right.
let hostPort = mach_host_self()
