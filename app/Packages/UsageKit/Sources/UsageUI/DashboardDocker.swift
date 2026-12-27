import SwiftUI
import UsageCore
import UsageTools

/// Every container grouped by Compose project, with health, CPU and memory, then Docker's disk use.
/// Read-only: nothing here starts, stops or removes anything.
struct DockerTab: View {
    let report: DockerReport?

    var body: some View {
        if let report, report.isRunning {
            VStack(alignment: .leading, spacing: Theme.gap) {
                DockerSection(report: report)
                ForEach(groups, id: \.name) { group in
                    ContainersTile(name: group.name, containers: group.containers)
                }
                DiskUsageTile(disk: report.disk)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "shippingbox").font(.system(size: 28)).foregroundStyle(Dot.sandInk2)
                Text(verbatim: message).font(.system(size: 13)).foregroundStyle(Dot.sandInk2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        }
    }

    private var message: String {
        switch report?.state {
        case nil: L("Asking Docker…")
        case "not_installed":
            L("Docker is not installed. Burnrate looks for the docker command from Docker Desktop, OrbStack, Colima or Homebrew.")
        default: L("Docker is not running. Open Docker Desktop (or your engine) and this fills in.")
        }
    }

    private var groups: [(name: String, containers: [DockerReport.Container])] {
        guard let report else { return [] }
        return report.projects.map { project in
            (project.name, report.containers.filter { ($0.composeProject ?? "") == project.name })
        }
    }
}

private struct ContainersTile: View {
    let name: String
    let containers: [DockerReport.Container]

    var body: some View {
        Tile(icon: name.isEmpty ? "cube" : "square.stack.3d.up", title: name.isEmpty ? L("Other containers") : name,
             chip: L("\(containers.filter { $0.state == "running" }.count) of \(containers.count) running")) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 7) {
                GridRow {
                    ForEach([L("Container"), L("Image"), L("Status"), L("CPU"), L("Memory"), L("Ports")], id: \.self) {
                        Text(verbatim: $0)
                    }
                }
                .font(Dot.small).foregroundStyle(Dot.ink2)
                ForEach(containers) { c in
                    GridRow {
                        HStack(spacing: 6) {
                            Circle().fill(color(c)).frame(width: 6, height: 6)
                            Text(verbatim: c.name).lineLimit(1)
                        }
                        Text(verbatim: c.image).foregroundStyle(Dot.ink2).lineLimit(1)
                        Text(verbatim: c.status).foregroundStyle(c.health == "unhealthy" ? Theme.over : Dot.ink).lineLimit(1)
                        Text(verbatim: c.cpuPercent.map { String(format: "%.1f%%", $0) } ?? "—")
                        Text(verbatim: c.memoryBytes.map { MacText.bytes($0) } ?? "—")
                        Text(verbatim: c.ports.flatMap { $0.isEmpty ? nil : $0 } ?? "—").foregroundStyle(Dot.ink2).lineLimit(1)
                    }
                    .font(Dot.rowValue)
                }
            }
        }
    }

    private func color(_ c: DockerReport.Container) -> Color {
        if c.health == "unhealthy" { return Theme.over }
        return c.state == "running" ? Theme.live : Dot.ink2
    }
}

private struct DiskUsageTile: View {
    let disk: [DockerReport.DiskUsage]

    var body: some View {
        Tile(icon: "externaldrive", title: L("Docker disk use")) {
            VStack(spacing: 8) {
                ForEach(disk, id: \.kind) { d in
                    DetailRow(label: L("\(d.kind) · \(d.active) of \(d.total) in use"),
                              value: L("\(MacText.bytes(d.sizeBytes)) · \(MacText.bytes(d.reclaimableBytes)) reclaimable"))
                }
            }
        }
    }
}
