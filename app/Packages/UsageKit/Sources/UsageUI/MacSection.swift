import MacMonitor
import SwiftUI
import UsageCore

/// This Mac at a glance: a "Mac" title with the health score that folds the section (showing a
/// single-line CPU, GPU, memory, disk and power strip while folded), then CPU, GPU, memory and disk
/// tiles, each with its own temperature in the corner, and small boxes for network, disk activity,
/// fan and power. A sensor this Mac does not have shows as "—" or not at all, never a guess.
struct MacSection: View {
    let snapshot: MacSnapshot
    let cpuHistory: [Double]
    var gpuHistory: [Double] = []
    @Binding var open: Bool
    /// Two in the panel, four across in the dashboard.
    var columns = 2
    /// The small boxes three across in the panel's narrow width, one line each.
    var statColumns: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Dot.gap) {
            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { open.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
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
                    .help(MacText.healthNote(snapshot.health))
                    if !open {
                        MacCompactRow(snapshot: snapshot)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                LazyVGrid(columns: grid, spacing: Dot.gap) {
                    CPUTile(cpu: snapshot.cpu, chip: snapshot.machine.chip, thermal: snapshot.thermal, history: cpuHistory)
                    GPUTile(usage: snapshot.gpuUsage, celsius: snapshot.thermal.gpu?.average,
                            watts: snapshot.power.gpuWatts, history: gpuHistory)
                    MemoryTile(memory: snapshot.memory, celsius: snapshot.thermal.memory?.max)
                    DiskTile(volume: snapshot.startup, smart: snapshot.smart)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                let stats = statColumns ?? columns
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: stats), spacing: 8) {
                    MacStats(snapshot: snapshot, compact: statColumns != nil)
                }
                .transition(.opacity)
            }
        }
    }

    private var grid: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Dot.gap), count: columns)
    }
}

/// Single-line summary bar shown while the Mac section is folded: CPU, GPU, memory, disk and watts.
private struct MacCompactRow: View {
    let snapshot: MacSnapshot

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(size: 10.5)
            row(size: 9.5)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .dotTile(radius: 12)
    }

    private func row(size: CGFloat) -> some View {
        HStack(spacing: 0) {
            item(label: L("CPU"), value: snapshot.cpu.map { MacText.percent($0.usage) } ?? "—",
                 color: cpuTint(snapshot.cpu, snapshot.thermal, normal: Dot.unit))
                .help(snapshot.thermal.cpu.map { MacText.celsius($0.average) } ?? "")
            separator
            item(label: L("GPU"), value: snapshot.gpuUsage.map(MacText.percent) ?? "—",
                 color: (snapshot.gpuUsage ?? 0) >= 90 ? Theme.over : Dot.unit)
                .help(snapshot.thermal.gpu.map { MacText.celsius($0.average) } ?? "")
            separator
            item(label: L("Memory"), value: snapshot.memory.map { MacText.percent($0.usedPercent) } ?? "—",
                 color: memoryTint(snapshot.memory, normal: Dot.unit))
                .help(snapshot.memory.map { L("\(MacText.bytes($0.usedBytes)) of \(MacText.bytes($0.totalBytes))") } ?? "")
            separator
            item(label: L("Disk"), value: snapshot.startup.map { MacText.percent($0.usedPercent) } ?? "—",
                 color: diskTint(snapshot.startup, snapshot.smart, normal: Dot.unit))
                .help(snapshot.startup.map { L("\(MacText.diskBytes($0.availableBytes)) free") } ?? "")
            separator
            HStack(spacing: 2.5) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: size - 1.5, weight: .semibold))
                    .foregroundStyle(Dot.ink2)
                Text(verbatim: snapshot.power.systemWatts.map(MacText.watts) ?? "—")
                    .foregroundStyle(Dot.unit)
            }
            .fixedSize(horizontal: true, vertical: false)
            .help(L("What the whole Mac draws, from the power controller"))
        }
        .font(.system(size: size).monospacedDigit())
        .lineLimit(1)
    }

    private var separator: some View {
        Group {
            Spacer(minLength: 3)
            Rectangle().fill(Dot.hairline).frame(width: 0.5, height: 10)
            Spacer(minLength: 3)
        }
    }

    private func item(label: String, value: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Text(verbatim: label).foregroundStyle(Dot.ink2)
            Text(verbatim: value).foregroundStyle(color)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

private func cpuTint(_ cpu: CPU?, _ thermal: Thermal, normal: Color = Dot.ink) -> Color {
    if (cpu?.usage ?? 0) >= 90 || thermal.state == .serious || thermal.state == .critical { return Theme.over }
    return thermal.state == .fair ? Dot.orange : normal
}

private func memoryTint(_ memory: Memory?, normal: Color = Dot.ink) -> Color {
    switch memory?.pressure {
    case .critical: Theme.over
    case .warning: Dot.orange
    default: normal
    }
}

private func diskTint(_ volume: Volume?, _ smart: Smart?, normal: Color = Dot.ink) -> Color {
    (smart?.failing == true || (volume?.availableBytes ?? .max) < MacText.lowDisk) ? Theme.over : normal
}

/// One small Mac tile: a label with an optional note and temperature, a dot-matrix value and a footer.
private struct MacTile<Footer: View>: View {
    let label: String
    var trailing: String?
    var celsius: Double?
    let value: String
    var color: Color = Dot.ink
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: label).lineLimit(1)
                Spacer(minLength: 4)
                if let trailing { Text(verbatim: trailing).lineLimit(1) }
                if let celsius { TempBadge(celsius: celsius) }
            }
            .font(Dot.label)
            .foregroundStyle(Dot.ink2)
            .frame(height: 18)
            DotMatrixText(text: value, dot: 3, color: color)
                .padding(.top, 8).padding(.bottom, 9)
            footer
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dotTile()
        .accessibilityElement(children: .combine)
    }
}

/// A sensor's temperature in a tile's corner: "59°C", orange from 80 °C, red from 90 °C.
struct TempBadge: View {
    let celsius: Double

    var body: some View {
        Text(verbatim: MacText.celsius(celsius))
            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
            .foregroundStyle(color ?? Dot.unit)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background((color ?? .white).opacity(color == nil ? 0.10 : 0.18), in: .rect(cornerRadius: 5, style: .continuous))
            .fixedSize()
    }

    private var color: Color? {
        if celsius >= SystemAlerts.hotCelsius { return Theme.over }
        return celsius >= 80 ? Dot.orange : nil
    }
}

/// The last 16 readings as a three-row dot strip, empty columns first until there are 16.
private func activity(_ history: [Double]) -> some View {
    let levels = history.suffix(16).map { min(Int(($0 / 100 * 3).rounded(.up)), 3) }
    return DotActivity(levels: Array(repeating: 0, count: 16 - levels.count) + levels, rows: 3)
}

private func footerText(_ text: String) -> some View {
    Text(verbatim: text.isEmpty ? " " : text)
        .font(Dot.small).foregroundStyle(Dot.ink2).lineLimit(1).minimumScaleFactor(0.85)
        .padding(.top, 6)
}

private struct CPUTile: View {
    let cpu: CPU?
    let chip: String
    let thermal: Thermal
    let history: [Double]

    var body: some View {
        MacTile(label: L("CPU"), trailing: MacText.chipName(chip), celsius: thermal.cpu?.average,
                value: cpu.map { MacText.percent($0.usage) } ?? "—", color: color) {
            activity(history)
            footerText(footer)
        }
        .help(help)
    }

    private var footer: String {
        let load = cpu.map { L("load \(MacText.load($0.load))") } ?? ""
        guard thermal.state != .nominal else { return load }
        return [MacText.thermalState(thermal.state), load].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var color: Color { cpuTint(cpu, thermal) }

    private var help: String {
        var lines = cpu.map { [$0.clusters.map { "\($0.name) \(MacText.percent($0.usage))" }.joined(separator: " · ")] } ?? []
        if thermal.cpu == nil {
            lines.append(L("This Mac does not report a CPU temperature."))
        } else {
            let hottest = thermal.cpu.map { MacText.degrees($0.max) } ?? "—"
            lines.append(L("Average of the CPU sensors. Hottest now: \(hottest); peak in the last 5 minutes: \(thermal.peak.map(MacText.degrees) ?? "—")"))
        }
        return lines.joined(separator: "\n")
    }
}

private struct GPUTile: View {
    let usage: Double?
    let celsius: Double?
    let watts: Double?
    let history: [Double]

    var body: some View {
        MacTile(label: L("GPU"), celsius: celsius, value: usage.map(MacText.percent) ?? "—",
                color: (usage ?? 0) >= 90 ? Theme.over : Dot.ink) {
            activity(history)
            footerText(footer)
        }
        .help(usage == nil ? L("This Mac does not report GPU usage.") : L("GPU busy share, from the graphics driver"))
    }

    private var footer: String {
        [usage.map { $0 < 5 ? L("idle") : L("busy") }, watts.map(MacText.watts)].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct MemoryTile: View {
    let memory: Memory?
    let celsius: Double?

    var body: some View {
        MacTile(label: L("Memory"), trailing: memory.flatMap { $0.pressure == .normal ? nil : MacText.pressure($0.pressure) },
                celsius: celsius, value: memory.map { MacText.percent($0.usedPercent) } ?? "—", color: color) {
            DrawIn { TickSlider(fraction: (memory?.usedPercent ?? 0) / 100, progress: $0) }
            footerText(memory.map { L("\(MacText.bytes($0.usedBytes)) of \(MacText.bytes($0.totalBytes))") } ?? "")
        }
        .help(memory.map { m in
            L("App \(MacText.bytes(m.appBytes)) · wired \(MacText.bytes(m.wiredBytes)) · compressed \(MacText.bytes(m.compressedBytes)) · swap \(MacText.bytes(m.swapUsedBytes))")
        } ?? "")
    }

    private var color: Color { memoryTint(memory) }
}

/// The startup disk: its fill, and the temperature and wear of the drive it sits on, which can be an
/// external enclosure rather than the Mac's own SSD.
private struct DiskTile: View {
    let volume: Volume?
    let smart: Smart?

    var body: some View {
        MacTile(label: L("Disk"), trailing: smart?.failing == true ? L("failing") : nil, celsius: smart?.celsius,
                value: volume.map { MacText.percent($0.usedPercent) } ?? "—", color: color) {
            DrawIn { TickSlider(fraction: (volume?.usedPercent ?? 0) / 100, progress: $0) }
            footerText(volume.map { L("\(MacText.diskBytes($0.availableBytes)) free") } ?? "")
        }
        .help(help)
    }

    private var help: String {
        guard let smart else { return L("The startup disk does not report SMART health.") }
        let wear = L("SSD health: \(Int(smart.percentUsed))% of its rated wear used.")
        return smart.name.map { "\($0)\n\(wear)" } ?? wear
    }

    private var color: Color { diskTint(volume, smart) }
}

/// Network, disk activity, fan and power as small boxes; a Mac without a fan has no fan box. Compact
/// (three across in the panel), the fan rides in the power box.
private struct MacStats: View {
    let snapshot: MacSnapshot
    var compact = false

    var body: some View {
        StatBox(icon: "network", label: L("Network"), compact: compact,
                value: snapshot.network.map { "↓\(MacText.rate($0.downBytesPerSec)) ↑\(MacText.rate($0.upBytesPerSec))" })
            .help(L("Network per second, without loopback and VPN tunnels"))
        StatBox(icon: "internaldrive", label: compact ? L("Disk I/O") : L("Disk activity"), compact: compact,
                value: snapshot.diskIO.map { "R \(MacText.rate($0.readBytesPerSec)) W \(MacText.rate($0.writeBytesPerSec))" })
            .help(L("Reads and writes per second on every disk"))
        let fan = snapshot.fans.first
        if let fan, !compact {
            StatBox(icon: "fan", label: L("Fan"), value: L("\(Int(fan.rpm.rounded())) rpm"), note: MacText.percent(fan.percent))
        }
        StatBox(icon: "bolt", label: L("Power"), compact: compact, value: snapshot.power.systemWatts.map(MacText.watts),
                note: compact ? fan.map { L("fan \(MacText.percent($0.percent))") }
                    : snapshot.power.cpuWatts.map { L("CPU \(MacText.watts($0))") })
            .help(powerHelp(fan))
    }

    private func powerHelp(_ fan: Fan?) -> String {
        let power = L("What the whole Mac draws, from the power controller")
        guard compact, let fan else { return power }
        return power + "\n" + L("Fan: \(String(Int(fan.rpm.rounded()))) rpm")
    }
}

/// A small boxed reading: an icon and label above one line of numbers. The note sits beside the
/// label, or beside the number when compact.
private struct StatBox: View {
    let icon: String
    let label: String
    var compact = false
    let value: String?
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 5) {
            HStack(spacing: compact ? 4 : 5) {
                Image(systemName: icon).font(.system(size: 9, weight: .medium)).frame(width: 11)
                Text(verbatim: label).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                if !compact, let note { Text(verbatim: note).lineLimit(1) }
            }
            .font(compact ? .system(size: 10.5) : Dot.small)
            .foregroundStyle(Dot.ink2)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: value ?? "—")
                    .font(compact ? .system(size: 11.5).monospacedDigit() : Dot.rowValue)
                    .foregroundStyle(Dot.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                if compact, let note {
                    Spacer(minLength: 2)
                    Text(verbatim: note).font(.system(size: 10).monospacedDigit()).foregroundStyle(Dot.ink2).lineLimit(1).fixedSize()
                }
            }
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 9 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile(radius: compact ? 13 : 14)
        .accessibilityElement(children: .combine)
    }
}
