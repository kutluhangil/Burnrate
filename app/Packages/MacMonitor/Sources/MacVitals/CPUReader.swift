import Darwin
import Foundation
import IOKit

/// CPU load per core and per cluster from the kernel's tick counters; usage is the difference
/// between two samples.
public final class CPUReader {
    /// user, system, idle, nice ticks for one core.
    typealias Ticks = [UInt32]

    private let layout: [(name: String, count: Int)]
    private var previous: [Ticks] = []

    public init() {
        layout = Self.readLayout()
        previous = Self.ticks() ?? []
    }

    public func sample() -> CPU? {
        guard let now = Self.ticks(), let usage = Self.busyShare(previous, now) else { return nil }
        let cores = Self.coreUsage(previous, now)
        previous = now
        var load = [0.0, 0.0, 0.0]
        getloadavg(&load, 3)
        return CPU(usage: usage, clusters: Self.clusters(layout, cores), load: load, uptime: Self.uptime() ?? 0)
    }

    private static func ticks() -> [Ticks]? {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(hostPort, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let raw = UnsafeBufferPointer(start: info, count: Int(infoCount)).map { UInt32(bitPattern: $0) }
        let states = Int(CPU_STATE_MAX)
        return stride(from: 0, to: raw.count - states + 1, by: states).map { Array(raw[$0..<$0 + states]) }
    }

    /// Busy and total ticks between two readings of one core; counters that wrap still give a delta.
    private static func delta(_ before: Ticks, _ after: Ticks) -> (busy: UInt64, total: UInt64) {
        func d(_ i: Int) -> UInt64 { UInt64(after[i] &- before[i]) }
        let busy = d(Int(CPU_STATE_USER)) + d(Int(CPU_STATE_SYSTEM)) + d(Int(CPU_STATE_NICE))
        return (busy, busy + d(Int(CPU_STATE_IDLE)))
    }

    private static func percent(_ d: (busy: UInt64, total: UInt64)) -> Double {
        d.total == 0 ? 0 : Double(d.busy) * 100 / Double(d.total)
    }

    /// Busy share of each core between two samples. A core missing from `before` reads 0.
    static func coreUsage(_ before: [Ticks], _ after: [Ticks]) -> [Double] {
        after.enumerated().map { i, now in i < before.count ? percent(delta(before[i], now)) : 0 }
    }

    /// Busy share across all cores, weighted by ticks. Nil until two samples exist.
    static func busyShare(_ before: [Ticks], _ after: [Ticks]) -> Double? {
        guard before.count == after.count, !after.isEmpty else { return nil }
        let sum = zip(before, after).map { delta($0, $1) }.reduce((busy: UInt64(0), total: UInt64(0))) {
            ($0.busy + $1.busy, $0.total + $1.total)
        }
        return percent(sum)
    }

    static func clusters(_ layout: [(name: String, count: Int)], _ cores: [Double]) -> [CPU.Cluster] {
        var start = 0
        var out: [CPU.Cluster] = []
        for (name, count) in layout {
            guard start + count <= cores.count else { break }
            let slice = Array(cores[start..<start + count])
            start += count
            out.append(CPU.Cluster(name: name, usage: slice.reduce(0, +) / Double(max(slice.count, 1)), cores: slice))
        }
        if out.isEmpty && !cores.isEmpty {
            out.append(CPU.Cluster(name: "CPU", usage: cores.reduce(0, +) / Double(cores.count), cores: cores))
        }
        return out
    }

    /// Groups consecutive cores of one cluster type, then names each group after the perf level with
    /// the same core count. Two levels with equal counts fall back to the letter.
    static func layout(cores: [(id: Int, kind: String)], levels: [(name: String, count: Int)]) -> [(name: String, count: Int)] {
        var groups: [(name: String, count: Int)] = []
        for core in cores {
            if let last = groups.last, last.name == core.kind {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((core.kind, 1))
            }
        }
        return groups.map { group in
            let matches = levels.filter { $0.count == group.count }
            if matches.count == 1 { return (matches[0].name, group.count) }
            switch group.name {
            case "E": return ("Efficiency", group.count)
            case "P": return ("Performance", group.count)
            default: return group
            }
        }
    }

    /// Core clusters in logical CPU order, named from `hw.perflevelN`.
    private static func readLayout() -> [(name: String, count: Int)] {
        let cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        defer { if cpus != 0 { IOObjectRelease(cpus) } }
        let children = cpus == 0 ? [] : IOKitHelper.children(of: cpus, plane: kIODeviceTreePlane)
        defer { children.forEach { IOObjectRelease($0) } }
        let cores = children.compactMap { cpu -> (id: Int, kind: String)? in
            guard let id = IOKitHelper.integer(IOKitHelper.property(cpu, "logical-cpu-id")),
                  let kind = IOKitHelper.text(IOKitHelper.property(cpu, "cluster-type")) else { return nil }
            return (Int(id), kind)
        }.sorted { $0.id < $1.id }
        let count = Sysctl.value("hw.nperflevels", as: Int32.self) ?? 0
        let levels = (0..<count).compactMap { n -> (name: String, count: Int)? in
            guard let name = Sysctl.string("hw.perflevel\(n).name"),
                  let cpus = Sysctl.value("hw.perflevel\(n).logicalcpu", as: Int32.self) else { return nil }
            return (name, Int(cpus))
        }
        return layout(cores: cores, levels: levels)
    }

    private static func uptime() -> TimeInterval? {
        guard let boot = Sysctl.value("kern.boottime", as: timeval.self) else { return nil }
        return max(Date().timeIntervalSince1970 - TimeInterval(boot.tv_sec), 0)
    }
}
