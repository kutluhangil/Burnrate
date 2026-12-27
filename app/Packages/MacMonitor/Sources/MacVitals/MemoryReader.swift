import Darwin
import Foundation

/// Memory as Activity Monitor counts it, plus swap and the kernel's pressure level.
public enum MemoryReader {
    /// Page counts from `host_statistics64`, in the units the split needs.
    struct Pages {
        var internalPages: UInt64 = 0
        var purgeable: UInt64 = 0
        var wired: UInt64 = 0
        var compressed: UInt64 = 0
        var external: UInt64 = 0
    }

    /// Activity Monitor's split. App memory excludes purgeable pages; cache includes them.
    static func split(_ pages: Pages, pageSize: UInt64, total: UInt64, pressure: Pressure) -> Memory {
        func bytes(_ n: UInt64) -> UInt64 { n.multipliedReportingOverflow(by: pageSize).overflow ? .max : n * pageSize }
        let app = bytes(pages.internalPages > pages.purgeable ? pages.internalPages - pages.purgeable : 0)
        let wired = bytes(pages.wired)
        let compressed = bytes(pages.compressed)
        let used = app.addingReportingOverflow(wired).partialValue.addingReportingOverflow(compressed).partialValue
        return Memory(totalBytes: total, usedBytes: min(used, total), appBytes: app, wiredBytes: wired,
                      compressedBytes: compressed, cachedBytes: bytes(pages.external + pages.purgeable),
                      swapUsedBytes: 0, swapTotalBytes: 0, pressure: pressure)
    }

    /// `kern.memorystatus_vm_pressure_level`: 1 normal, 2 warning, 4 critical.
    static func pressure(_ level: Int32) -> Pressure {
        switch level {
        case 4: .critical
        case 2: .warning
        default: .normal
        }
    }

    public static func sample() -> Memory? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let status = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(hostPort, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS, let total = Sysctl.value("hw.memsize", as: UInt64.self) else { return nil }
        let pages = Pages(internalPages: UInt64(stats.internal_page_count), purgeable: UInt64(stats.purgeable_count),
                          wired: UInt64(stats.wire_count), compressed: UInt64(stats.compressor_page_count),
                          external: UInt64(stats.external_page_count))
        let level = Sysctl.value("kern.memorystatus_vm_pressure_level", as: Int32.self) ?? 1
        var memory = split(pages, pageSize: UInt64(getpagesize()), total: total, pressure: pressure(level))
        if let swap = Sysctl.value("vm.swapusage", as: xsw_usage.self) {
            memory.swapUsedBytes = swap.xsu_used
            memory.swapTotalBytes = swap.xsu_total
        }
        return memory
    }
}
