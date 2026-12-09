import MacMonitor
import SwiftUI
import UsageCore

/// This Mac at a glance: a "Mac" title with the health score that folds the section, then CPU,
/// memory, temperature and disk tiles and one line of network, fan, power and GPU. A sensor this Mac
/// does not have shows as "—", never a guess.
struct MacSection: View {
    let snapshot: MacSnapshot
    let cpuHistory: [Double]
    @Binding var open: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Dot.gap) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(L("Mac")).font(Dot.label).foregroundStyle(Dot.sandInk2)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Dot.sandInk2)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Spacer(minLength: 4)
                    DotBadge(text: MacText.health(snapshot.health))
                }
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(MacText.healthNote(snapshot.health))
            if open {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Dot.gap), GridItem(.flexible())], spacing: Dot.gap) {
                    CPUTile(cpu: snapshot.cpu, chip: snapshot.machine.chip, history: cpuHistory)
                    MemoryTile(memory: snapshot.memory)
                    TemperatureTile(thermal: snapshot.thermal)
                    DiskTile(volume: snapshot.startup, smart: snapshot.smart)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                MacLine(snapshot: snapshot).transition(.opacity)
            }
        }
    }
}

/// One small Mac tile: a label, a dot-matrix value and a footer.
private struct MacTile<Footer: View>: View {
    let label: String
    var trailing: String?
    let value: String
    var color: Color = Dot.ink
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DotLabel(text: label, trailing: trailing)
            DotMatrixText(text: value, dot: 3, color: color)
                .padding(.top, 10).padding(.bottom, 9)
            footer
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
        .accessibilityElement(children: .combine)
    }
}

private struct CPUTile: View {
    let cpu: CPU?
    let chip: String
    let history: [Double]

    var body: some View {
        MacTile(label: L("CPU"), trailing: MacText.chipName(chip), value: cpu.map { MacText.percent($0.usage) } ?? "—",
                color: (cpu?.usage ?? 0) >= 90 ? Theme.over : Dot.ink) {
            DotActivity(levels: history.suffix(16).map { min(Int(($0 / 100 * 3).rounded(.up)), 3) }, rows: 3)
            Text(verbatim: cpu.map { L("load \(MacText.load($0.load))") } ?? " ")
                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
                .padding(.top, 6)
        }
        .help(cpu.map { $0.clusters.map { "\($0.name) \(MacText.percent($0.usage))" }.joined(separator: " · ") } ?? "")
    }
}

private struct MemoryTile: View {
    let memory: Memory?

    var body: some View {
        MacTile(label: L("Memory"), trailing: memory.map { MacText.pressure($0.pressure) },
                value: memory.map { MacText.percent($0.usedPercent) } ?? "—", color: color) {
            DrawIn { TickSlider(fraction: (memory?.usedPercent ?? 0) / 100, progress: $0) }
            Text(verbatim: memory.map { L("\(MacText.bytes($0.usedBytes)) of \(MacText.bytes($0.totalBytes))") } ?? " ")
                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
                .padding(.top, 6)
        }
        .help(memory.map { m in
            L("App \(MacText.bytes(m.appBytes)) · wired \(MacText.bytes(m.wiredBytes)) · compressed \(MacText.bytes(m.compressedBytes)) · swap \(MacText.bytes(m.swapUsedBytes))")
        } ?? "")
    }

    private var color: Color {
        switch memory?.pressure {
        case .critical: Theme.over
        case .warning: Dot.orange
        default: Dot.ink
        }
    }
}

private struct TemperatureTile: View {
    let thermal: Thermal

    var body: some View {
        MacTile(label: L("Temperature"), trailing: thermal.state == .nominal ? nil : MacText.thermalState(thermal.state),
                value: thermal.cpu.map { MacText.degrees($0.max) } ?? "—", color: color) {
            DrawIn { TickSlider(fraction: ((thermal.cpu?.max ?? 0) - 30) / 70, progress: $0) }
            Text(verbatim: detail).font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
                .padding(.top, 6)
        }
        .help(thermal.cpu == nil ? L("This Mac does not report a CPU temperature.")
                                 : L("Hottest CPU sensor. Peak in the last 5 minutes: \(thermal.peak.map(MacText.degrees) ?? "—")"))
    }

    private var detail: String {
        var parts: [String] = []
        if let gpu = thermal.gpu { parts.append(L("GPU \(MacText.degrees(gpu.max))")) }
        if let ssd = thermal.ssd { parts.append(L("SSD \(MacText.degrees(ssd.max))")) }
        return parts.isEmpty ? L("no sensors") : parts.joined(separator: " · ")
    }

    private var color: Color {
        let celsius = thermal.cpu?.max ?? 0
        if celsius >= 90 || thermal.state == .critical || thermal.state == .serious { return Theme.over }
        return celsius >= 80 || thermal.state == .fair ? Dot.orange : Dot.ink
    }
}

private struct DiskTile: View {
    let volume: Volume?
    let smart: Smart?

    var body: some View {
        MacTile(label: L("Disk"), trailing: smart?.failing == true ? L("failing") : nil,
                value: volume.map { MacText.percent($0.usedPercent) } ?? "—", color: color) {
            DrawIn { TickSlider(fraction: (volume?.usedPercent ?? 0) / 100, progress: $0) }
            Text(verbatim: volume.map { L("\(MacText.bytes($0.availableBytes)) free") } ?? " ")
                .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
                .padding(.top, 6)
        }
        .help(smart.map { L("SSD health: \(Int($0.percentUsed))% of its rated wear used.") } ?? L("The SSD does not report SMART health."))
    }

    private var color: Color {
        if smart?.failing == true || (volume?.availableBytes ?? .max) < MacText.lowDisk { return Theme.over }
        return Dot.ink
    }
}

/// Network, fan, power and GPU on one line.
private struct MacLine: View {
    let snapshot: MacSnapshot

    var body: some View {
        HStack(spacing: 10) {
            item("arrow.down.arrow.up", snapshot.network.map { "↓\(MacText.rate($0.downBytesPerSec)) ↑\(MacText.rate($0.upBytesPerSec))" })
                .help(L("Network per second, without loopback and VPN tunnels"))
            if let fan = snapshot.fans.first { item("fan", L("\(Int(fan.rpm.rounded())) rpm")) }
            item("bolt", snapshot.power.systemWatts.map { String(format: "%.0f W", $0) })
            item("cube", snapshot.gpuUsage.map { L("GPU \(MacText.percent($0))") })
            Spacer(minLength: 0)
        }
        .font(Dot.small)
        .foregroundStyle(Dot.ink2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, Dot.padding)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
    }

    @ViewBuilder
    private func item(_ icon: String, _ text: String?) -> some View {
        if let text {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9))
                Text(verbatim: text)
            }
        }
    }
}

/// Words and numbers for the Mac section and the menu bar.
public enum MacText {
    /// Free space under this turns the disk tile red.
    static let lowDisk: UInt64 = 20 << 30

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    public static func degrees(_ celsius: Double) -> String { "\(Int(celsius.rounded()))°" }

    static func load(_ load: [Double]) -> String { load.map { String(format: "%.1f", $0) }.joined(separator: " ") }

    static func bytes(_ bytes: UInt64) -> String {
        format(Int64(clamping: bytes), .memory)
    }

    /// "34 KB": the arrows beside it already say it is per second.
    static func rate(_ bytesPerSec: Double) -> String {
        format(Int64(bytesPerSec.rounded()), .decimal)
    }

    /// Always digits: "0 KB", never "Zero KB".
    private static func format(_ count: Int64, _ style: ByteCountFormatter.CountStyle) -> String {
        let f = ByteCountFormatter()
        f.countStyle = style
        f.allowsNonnumericFormatting = false
        return f.string(fromByteCount: count)
    }

    /// "M6" from "Apple M6".
    static func chipName(_ chip: String) -> String? {
        let name = chip.replacingOccurrences(of: "Apple ", with: "")
        return name.isEmpty ? nil : name
    }

    static func health(_ health: Health) -> String { "\(health.score) · \(grade(health.grade))" }

    static func grade(_ grade: Health.Grade) -> String {
        switch grade {
        case .excellent: L("Excellent")
        case .good: L("Good")
        case .fair: L("Fair")
        case .poor: L("Poor")
        }
    }

    static func healthNote(_ health: Health) -> String {
        let p = health.penalties
        let factors = [(L("CPU"), p.cpu), (L("Memory"), p.memory), (L("Disk"), p.disk),
                       (L("Temperature"), p.thermal), (L("Disk activity"), p.io)]
        let lost = factors
            .filter { $0.1 >= 1 }
            .map { "\($0.0) −\(Int($0.1.rounded()))" }
        return lost.isEmpty ? L("Health 100: nothing is under strain.") : L("Health: \(lost.joined(separator: ", "))")
    }

    static func pressure(_ pressure: Pressure) -> String {
        switch pressure {
        case .normal: L("normal")
        case .warning: L("warning")
        case .critical: L("critical")
        }
    }

    static func thermalState(_ state: ThermalState) -> String {
        switch state {
        case .nominal: L("normal")
        case .fair: L("warm")
        case .serious: L("hot")
        case .critical: L("throttling")
        }
    }
}
