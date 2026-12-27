import Darwin
import Foundation
import MacVitals

/// Per-process CPU, memory and energy, as far as an unprivileged process can see. Processes owned by
/// other users (root daemons) refuse `proc_pid_rusage` and are skipped.
final class ProcessReader {
    /// How many processes each ranking keeps.
    static let keep = 50

    private struct Counters {
        var cpuNanos: UInt64
        var energyNanojoules: UInt64
    }

    private var previous: [Int32: Counters] = [:]
    private var taken = Date()
    /// mach time units → nanoseconds.
    private let timebase: (numer: UInt64, denom: UInt64)

    init() {
        var info = mach_timebase_info_data_t(numer: 1, denom: 1)
        mach_timebase_info(&info)
        timebase = (UInt64(info.numer), UInt64(max(info.denom, 1)))
    }

    func sample() -> [RunningProcess] {
        let now = Date()
        let seconds = now.timeIntervalSince(taken)
        taken = now
        var current: [Int32: Counters] = [:]
        var processes: [RunningProcess] = []
        for pid in Self.pids() {
            var usage = rusage_info_v6()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
            }
            guard status == 0 else { continue }
            let ticks = usage.ri_user_time &+ usage.ri_system_time
            let counters = Counters(cpuNanos: ticks.multipliedReportingOverflow(by: timebase.numer).partialValue / timebase.denom,
                                    energyNanojoules: usage.ri_energy_nj)
            current[pid] = counters
            // A process seen for the first time has no interval yet; it reads idle once.
            var cpu = 0.0, watts = 0.0
            if let before = previous[pid], seconds > 0 {
                cpu = rate(before.cpuNanos, counters.cpuNanos, seconds: seconds) / 1e9 * 100
                watts = rate(before.energyNanojoules, counters.energyNanojoules, seconds: seconds) / 1e9
            }
            processes.append(RunningProcess(pid: pid, name: "", cpu: cpu, memoryBytes: usage.ri_phys_footprint, powerWatts: watts))
        }
        previous = current
        return Self.top(processes, keep: Self.keep).map { p in
            var p = p
            p.name = Self.name(p.pid)
            return p
        }
    }

    /// The `keep` busiest processes plus the `keep` largest, without duplicates, busiest first.
    static func top(_ processes: [RunningProcess], keep: Int) -> [RunningProcess] {
        let largest = Set(processes.sorted { $0.memoryBytes > $1.memoryBytes }.prefix(keep).map(\.pid))
        return processes.sorted { $0.cpu > $1.cpu }.enumerated()
            .filter { rank, p in rank < keep || largest.contains(p.pid) }
            .map(\.element)
    }

    static func pids() -> [Int32] {
        let bytes = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard bytes > 0 else { return [] }
        // A little headroom covers processes started in between.
        var pids = [Int32](repeating: 0, count: Int(bytes) / MemoryLayout<Int32>.size + 64)
        let filled = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return pids.prefix(max(Int(filled), 0) / MemoryLayout<Int32>.size).filter { $0 > 0 }
    }

    /// The executable's file name; `proc_name` alone cuts names at 32 bytes.
    private static func name(_ pid: Int32) -> String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 {
            return (IOKitHelper.string(buffer) as NSString).lastPathComponent
        }
        return proc_name(pid, &buffer, UInt32(buffer.count)) > 0 ? IOKitHelper.string(buffer) : ""
    }
}
