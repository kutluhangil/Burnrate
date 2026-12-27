import Darwin
import Foundation
import IOKit
import MacVitals

/// Two cumulative byte counters and when they were read.
private struct Counters {
    let at: Date
    let first: UInt64
    let second: UInt64

    /// Per-second rates since `previous`; nil for the first reading.
    func rates(since previous: Counters?) -> (Double, Double)? {
        guard let previous else { return nil }
        let seconds = at.timeIntervalSince(previous.at)
        return (rate(previous.first, first, seconds: seconds), rate(previous.second, second, seconds: seconds))
    }
}

/// Mounted volumes and total disk throughput.
enum Volumes {
    /// Volumes a person would recognise: local, and not hidden from Finder (which drops the
    /// `/System/Volumes/*` system mounts).
    static func read() -> [Volume] {
        let capacity = getfsstat(nil, 0, MNT_NOWAIT)
        guard capacity > 0 else { return [] }
        // `[statfs]` would read as an array holding the statfs function.
        // swiftlint:disable:next syntactic_sugar
        let mounts = Array<statfs>(unsafeUninitializedCapacity: Int(capacity)) { buffer, count in
            let filled = getfsstat(buffer.baseAddress, Int32(MemoryLayout<statfs>.stride * buffer.count), MNT_NOWAIT)
            count = min(max(Int(filled), 0), buffer.count)
        }
        return mounts.compactMap { m in
            guard m.f_flags & UInt32(MNT_LOCAL) != 0, m.f_flags & UInt32(MNT_DONTBROWSE) == 0 else { return nil }
            let mountPoint = text(m.f_mntonname)
            let startup = mountPoint == "/"
            let block = UInt64(m.f_bsize)
            let free = m.f_bavail.multipliedReportingOverflow(by: block).partialValue
            return Volume(mountPoint: mountPoint,
                          name: startup ? nil : (mountPoint as NSString).lastPathComponent,
                          fileSystem: text(m.f_fstypename), startup: startup,
                          totalBytes: m.f_blocks.multipliedReportingOverflow(by: block).partialValue,
                          availableBytes: startup ? max(free, importantFree(mountPoint)) : free)
        }
    }

    /// Free space including purgeable files, as Finder and About This Mac show it; 0 when unknown.
    private static func importantFree(_ mountPoint: String) -> UInt64 {
        let values = try? URL(fileURLWithPath: mountPoint).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return UInt64(max(values?.volumeAvailableCapacityForImportantUsage ?? 0, 0))
    }

    private static func text<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) ?? "" }
    }
}

/// Turns the block storage drivers' cumulative byte counters into a rate.
final class DiskIOReader {
    private var previous: Counters?

    func sample() -> DiskIO? {
        guard let (read, write) = Self.totals() else { return nil }
        let now = Counters(at: Date(), first: read, second: write)
        defer { previous = now }
        return now.rates(since: previous).map { DiskIO(readBytesPerSec: $0.0, writeBytesPerSec: $0.1) }
    }

    /// Bytes read and written since boot, summed over every block storage driver.
    private static func totals() -> (UInt64, UInt64)? {
        IOKitHelper.withServices("IOBlockStorageDriver") { drivers in
            var totals: (UInt64, UInt64)?
            for driver in drivers {
                guard let stats = IOKitHelper.property(driver, "Statistics") else { continue }
                let read = UInt64(max(IOKitHelper.int(stats, "Bytes (Read)") ?? 0, 0))
                let write = UInt64(max(IOKitHelper.int(stats, "Bytes (Write)") ?? 0, 0))
                totals = ((totals?.0 ?? 0) + read, (totals?.1 ?? 0) + write)
            }
            return totals
        }
    }
}

/// Network throughput from the kernel's 64-bit interface counters. No packets are sent.
final class NetworkReader {
    private var previous: Counters?

    func sample() -> Network? {
        guard let bytes = Sysctl.bytes([CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]) else { return nil }
        let (down, up) = Self.totals(bytes)
        let now = Counters(at: Date(), first: down, second: up)
        defer { previous = now }
        return now.rates(since: previous).map { Network(downBytesPerSec: $0.0, upBytesPerSec: $0.1) }
    }

    /// Bytes in and out since boot over physical-ish interfaces: up, not loopback, and not
    /// point-to-point (VPN tunnels would count the same traffic twice).
    static func totals(_ buffer: [UInt8]) -> (down: UInt64, up: UInt64) {
        let skip = Int32(IFF_LOOPBACK | IFF_POINTOPOINT)
        let header = MemoryLayout<if_msghdr2>.size
        var down: UInt64 = 0, up: UInt64 = 0
        var offset = 0
        buffer.withUnsafeBytes { raw in
            while offset + 4 <= raw.count {
                let length = Int(raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard length > 0 else { break }
                if Int32(raw[offset + 3]) == RTM_IFINFO2 && offset + header <= raw.count {
                    let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if message.ifm_flags & Int32(IFF_UP) != 0 && message.ifm_flags & skip == 0 {
                        down &+= message.ifm_data.ifi_ibytes
                        up &+= message.ifm_data.ifi_obytes
                    }
                }
                offset += length
            }
        }
        return (down, up)
    }
}

/// GPU utilisation, as the accelerator driver reports it to Activity Monitor.
enum GPUReader {
    /// The busiest GPU's "Device Utilization %". Nil when no accelerator publishes statistics.
    static func usage() -> Double? {
        IOKitHelper.withServices("IOAccelerator") { gpus in
            gpus.compactMap { IOKitHelper.int(IOKitHelper.property($0, "PerformanceStatistics"), "Device Utilization %") }
                .max()
                .map { Double(min(max($0, 0), 100)) }
        }
    }
}
