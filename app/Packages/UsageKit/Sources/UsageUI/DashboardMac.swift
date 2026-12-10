import Charts
import MacMonitor
import SwiftUI

/// This Mac in detail: CPU per core, memory, temperatures, disks, network, power, the 7-day history
/// and the busiest processes. The dashboard samples every 2 seconds, with processes while this tab shows.
struct MacTab: View {
    let mac: MacMonitor?
    @State private var byMemory = false

    var body: some View {
        if let mac, let s = mac.snapshot {
            VStack(alignment: .leading, spacing: Theme.gap) {
                HStack(alignment: .top, spacing: Theme.gap) {
                    CPUDetail(cpu: s.cpu, machine: s.machine, health: s.health)
                    MemoryDetail(memory: s.memory)
                    ThermalDetail(thermal: s.thermal, smart: s.smart, fans: s.fans, power: s.power, gpu: s.gpuUsage)
                }
                HStack(alignment: .top, spacing: Theme.gap) {
                    StorageDetail(snapshot: s)
                    ProcessTable(processes: s.processes, byMemory: $byMemory)
                }
                SectionTitle(text: L("Last 7 days"))
                HistoryCharts(history: mac.history)
            }
            .onAppear { mac.want(.processes, true) }
            .onDisappear { mac.want(.processes, false) }
        } else {
            Text(L("Reading this Mac…")).font(.system(size: 13)).foregroundStyle(Dot.sandInk2).padding(.top, 40)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct CPUDetail: View {
    let cpu: CPU?
    let machine: Machine
    let health: Health

    var body: some View {
        Tile(icon: "cpu", title: MacText.chipName(machine.chip) ?? "CPU", chip: MacText.health(health)) {
            if let cpu {
                VStack(alignment: .leading, spacing: 10) {
                    DotNumber(value: cpu.usage, format: { MacText.percent($0) }, dot: 4, live: true)
                    ForEach(cpu.clusters, id: \.name) { cluster in
                        VStack(alignment: .leading, spacing: 4) {
                            DetailRow(label: L("\(cluster.name) × \(cluster.cores.count)"), value: MacText.percent(cluster.usage))
                            HStack(alignment: .bottom, spacing: 3) {
                                ForEach(Array(cluster.cores.enumerated()), id: \.offset) { _, core in
                                    VStack {
                                        Spacer(minLength: 0)
                                        RoundedRectangle(cornerRadius: 1.5).fill(Dot.ink)
                                            .frame(height: max(2, 26 * core / 100))
                                    }
                                    .frame(maxWidth: 14, maxHeight: 26)
                                    .background(RoundedRectangle(cornerRadius: 1.5).fill(Theme.track))
                                }
                            }
                        }
                    }
                    DetailRow(label: L("Load"), value: MacText.load(cpu.load))
                    DetailRow(label: L("Up"), value: Duration.seconds(cpu.uptime)
                        .formatted(.units(allowed: [.days, .hours, .minutes], width: .narrow, maximumUnitCount: 2)))
                }
            }
        }
    }
}

private struct MemoryDetail: View {
    let memory: Memory?

    var body: some View {
        Tile(icon: "memorychip", title: L("Memory"), chip: memory.map { MacText.pressure($0.pressure) }) {
            if let m = memory {
                VStack(alignment: .leading, spacing: 8) {
                    DotNumber(value: m.usedPercent, format: { MacText.percent($0) }, dot: 4, live: true)
                    ShareBar(percent: m.usedPercent, color: m.pressure == .normal ? Dot.ink : Theme.over)
                    DetailRow(label: L("Used"), value: "\(MacText.bytes(m.usedBytes)) / \(MacText.bytes(m.totalBytes))")
                    DetailRow(label: L("App memory"), value: MacText.bytes(m.appBytes))
                    DetailRow(label: L("Wired"), value: MacText.bytes(m.wiredBytes))
                    DetailRow(label: L("Compressed"), value: MacText.bytes(m.compressedBytes))
                    DetailRow(label: L("Cached files"), value: MacText.bytes(m.cachedBytes))
                    DetailRow(label: L("Swap"), value: "\(MacText.bytes(m.swapUsedBytes)) / \(MacText.bytes(m.swapTotalBytes))")
                }
            }
        }
    }
}

private struct ThermalDetail: View {
    let thermal: Thermal
    let smart: Smart?
    let fans: [Fan]
    let power: Power
    let gpu: Double?

    var body: some View {
        Tile(icon: "thermometer.medium", title: L("Temperature"), chip: MacText.thermalState(thermal.state)) {
            VStack(alignment: .leading, spacing: 8) {
                row(L("CPU"), thermal.cpu)
                row(L("Performance cores"), thermal.cpuPerformance)
                row(L("Efficiency cores"), thermal.cpuEfficiency)
                row(L("GPU"), thermal.gpu)
                row(L("SoC"), thermal.soc)
                row(L("Internal SSD"), thermal.ssd)
                if let smart, smart.builtIn != true, let celsius = smart.celsius {
                    DetailRow(label: smart.name ?? L("Startup disk"), value: MacText.degrees(celsius),
                              valueColor: celsius > SystemAlerts.hotCelsius ? Theme.over : Dot.ink)
                }
                row(L("Memory"), thermal.memory)
                if let peak = thermal.peak { DetailRow(label: L("Peak, 5 min"), value: MacText.degrees(peak)) }
                ForEach(fans, id: \.index) { fan in
                    DetailRow(label: L("Fan \(fan.index + 1)"), value: L("\(Int(fan.rpm.rounded())) rpm · \(MacText.percent(fan.percent))"))
                }
                if let w = power.systemWatts { DetailRow(label: L("System power"), value: String(format: "%.1f W", w)) }
                if let w = power.gpuWatts { DetailRow(label: L("GPU power"), value: String(format: "%.1f W", w)) }
                if let gpu { DetailRow(label: L("GPU busy"), value: MacText.percent(gpu)) }
            }
        }
    }

    /// A sensor this Mac has; nothing for one it lacks.
    @ViewBuilder
    private func row(_ label: String, _ stat: Thermal.Stat?) -> some View {
        if let stat {
            DetailRow(label: label, value: MacText.degrees(stat.max), valueColor: stat.max > SystemAlerts.hotCelsius ? Theme.over : Dot.ink)
        }
    }
}

private struct StorageDetail: View {
    let snapshot: MacSnapshot

    var body: some View {
        Tile(icon: "internaldrive", title: L("Disks and network")) {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(snapshot.volumes, id: \.mountPoint) { v in
                    VStack(alignment: .leading, spacing: 4) {
                        DetailRow(label: v.mountPoint, value: L("\(MacText.diskBytes(v.availableBytes)) free of \(MacText.diskBytes(v.totalBytes))"),
                                  valueColor: v.availableBytes < MacText.lowDisk ? Theme.over : Dot.ink)
                        ShareBar(percent: v.usedPercent, color: v.availableBytes < MacText.lowDisk ? Theme.over : Dot.ink)
                    }
                }
                if let io = snapshot.diskIO {
                    DetailRow(label: L("Disk read / write"), value: "\(MacText.rate(io.readBytesPerSec))/s · \(MacText.rate(io.writeBytesPerSec))/s")
                }
                if let smart = snapshot.smart {
                    DetailRow(label: L("Startup disk health"), value: smart.failing ? L("Failing") : L("\(Int(smart.percentUsed))% worn"),
                              valueColor: smart.failing ? Theme.over : Dot.ink)
                }
                if let net = snapshot.network {
                    DetailRow(label: L("Network down / up"), value: "\(MacText.rate(net.downBytesPerSec))/s · \(MacText.rate(net.upBytesPerSec))/s")
                }
            }
        }
    }
}

private struct ProcessTable: View {
    let processes: [RunningProcess]
    @Binding var byMemory: Bool

    var body: some View {
        Tile(icon: "list.bullet.rectangle", title: L("Processes")) {
            VStack(alignment: .leading, spacing: 8) {
                SandPicker(selection: $byMemory, options: [(false, L("By CPU")), (true, L("By memory"))]).frame(width: 200)
                if processes.isEmpty {
                    Text(L("Reading processes…")).font(Theme.caption).foregroundStyle(Dot.ink2)
                }
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(sorted.prefix(12), id: \.pid) { p in
                        GridRow {
                            Text(verbatim: p.name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: String(format: "%.1f%%", p.cpu)).gridColumnAlignment(.trailing)
                            Text(verbatim: MacText.bytes(p.memoryBytes)).gridColumnAlignment(.trailing)
                            Text(verbatim: String(format: "%.1f W", p.powerWatts)).foregroundStyle(Dot.ink2).gridColumnAlignment(.trailing)
                        }
                        .font(Dot.rowValue)
                    }
                }
            }
        }
    }

    private var sorted: [RunningProcess] {
        processes.sorted { byMemory ? $0.memoryBytes > $1.memoryBytes : $0.cpu > $1.cpu }
    }
}

/// CPU, memory and CPU temperature over the last 7 days, from the history kept every 5 minutes.
struct HistoryCharts: View {
    let history: SystemHistory

    var body: some View {
        if history.points.count < 2 {
            Tile(icon: "chart.xyaxis.line", title: L("History")) {
                Text(L("Burnrate keeps one reading every 5 minutes; the charts fill in over the next hours."))
                    .font(Theme.caption).foregroundStyle(Dot.ink2)
            }
        } else {
            HStack(alignment: .top, spacing: Theme.gap) {
                chart(L("CPU"), \.cpu, unit: "%", color: Dot.teal, domain: 0...100)
                chart(L("Memory"), \.memory, unit: "%", color: Dot.pink, domain: 0...100)
                chart(L("CPU temperature"), \.cpuCelsius, unit: "°", color: Dot.orange, domain: 20...110)
            }
        }
    }

    private func chart(_ title: String, _ value: KeyPath<HistoryPoint, Double?>, unit: String, color: Color,
                       domain: ClosedRange<Double>) -> some View {
        let points = history.points.compactMap { p in p[keyPath: value].map { (p.at, $0) } }
        let latest = points.last.map { "\(Int($0.1.rounded()))\(unit)" }
        return Tile(title: title, chip: latest) {
            Chart(points, id: \.0) { point in
                AreaMark(x: .value("Time", point.0), yStart: .value(title, domain.lowerBound), yEnd: .value(title, point.1))
                    .foregroundStyle(color.opacity(0.25))
                LineMark(x: .value("Time", point.0), y: .value(title, point.1))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.4))
            }
            .chartYScale(domain: domain)
            .chartPlotStyle { $0.clipped() }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisGridLine().foregroundStyle(Theme.track)
                    AxisValueLabel(format: .dateTime.weekday(.narrow)).foregroundStyle(Dot.ink2)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.track)
                    AxisValueLabel().foregroundStyle(Dot.ink2)
                }
            }
            .frame(height: 120)
        }
    }
}
