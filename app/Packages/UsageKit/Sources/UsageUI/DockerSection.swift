import Observation
import SwiftUI
import UsageCore
import UsageTools

/// Docker's state, asked from the core (`burnrate-core docker`) only while something wants it: every
/// 5 seconds with the dashboard open, every 15 with the panel open, every 5 minutes for the alerts.
/// `docker stats` measures for about a second, so nothing runs with no container up.
@MainActor @Observable
public final class DockerMonitor {
    public enum Demand: Hashable, Sendable {
        case dashboard, panel, alerts

        var interval: Duration {
            switch self {
            case .dashboard: .seconds(5)
            case .panel: .seconds(15)
            case .alerts: .seconds(300)
            }
        }
    }

    public private(set) var report: DockerReport?
    /// The bundled core; nil until the app found it.
    @ObservationIgnored public var core: URL? { didSet { restart() } }
    /// Called after each report (the app's alerts).
    @ObservationIgnored public var onReport: ((DockerReport) -> Void)?
    @ObservationIgnored private var demands: Set<Demand> = []
    @ObservationIgnored private var loop: Task<Void, Never>?

    public init() {}

    /// A monitor that never asks and always shows `report` (snapshot tests, previews).
    public init(preview report: DockerReport) {
        self.report = report
    }

    public func want(_ demand: Demand, _ on: Bool) {
        let before = demands
        if on { demands.insert(demand) } else { demands.remove(demand) }
        if demands != before { restart() }
    }

    private func restart() {
        loop?.cancel()
        loop = nil
        guard let core, let interval = demands.map(\.interval).min() else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let report = await DockerReport.read(core: core)
                guard !Task.isCancelled else { return }
                if let report {
                    self?.report = report
                    self?.onReport?(report)
                }
                try? await Task.sleep(for: interval, tolerance: interval / 5)
            }
        }
    }
}

/// Docker in the panel: running and unhealthy counts, CPU and memory of the running containers, then
/// one row per Compose project. Hidden where Docker is not installed.
struct DockerSection: View {
    let report: DockerReport
    var stretch = false

    var body: some View {
        Tile(icon: "shippingbox", title: L("Docker"), chip: chip, stretch: stretch) {
            if report.isRunning {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: summary).font(Dot.small).foregroundStyle(Dot.ink2)
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .padding(.bottom, 4)
                    ForEach(Array(projects.prefix(Self.rows).enumerated()), id: \.offset) { i, project in
                        ProjectRow(project: project)
                            .overlay(alignment: .top) {
                                if i > 0 { Rectangle().fill(Theme.tileStroke).frame(height: 0.5) }
                            }
                    }
                    if report.projects.count > Self.rows {
                        Text(L("\(report.projects.count - Self.rows) more projects"))
                            .font(Dot.small).foregroundStyle(Theme.tertiary).padding(.top, 4)
                    }
                    if report.containers.isEmpty {
                        Text(L("No containers.")).font(Theme.caption).foregroundStyle(Theme.tertiary)
                    }
                }
            } else {
                Text(L("Docker is not running.")).font(Theme.caption).foregroundStyle(Theme.tertiary)
            }
        }
        .help(report.serverVersion.map { L("Docker \($0) · read-only: info, ps, stats and system df") } ?? "")
    }

    /// Projects shown before "n more".
    static let rows = 5

    /// Trouble first: unhealthy projects, then ones with stopped containers, then the rest in the core's order.
    private var projects: [DockerReport.Project] {
        report.projects.enumerated().sorted { a, b in
            let rank = { (p: DockerReport.Project) in p.unhealthy > 0 ? 0 : p.running < p.containers ? 1 : 2 }
            return (rank(a.element), a.offset) < (rank(b.element), b.offset)
        }.map(\.element)
    }

    private var chip: String? {
        guard report.isRunning else { return nil }
        return L("\(report.running) of \(report.containers.count) running")
    }

    private var summary: String {
        var parts: [String] = []
        if let cpu = report.cpuPercent { parts.append(L("CPU \(MacText.percent(cpu))")) }
        if let memory = report.memoryBytes { parts.append(MacText.bytes(memory)) }
        parts.append(L("disk \(MacText.bytes(report.diskBytes))"))
        if report.unhealthy > 0 { parts.append(L("\(report.unhealthy) unhealthy")) }
        return parts.joined(separator: " · ")
    }
}

private struct ProjectRow: View {
    let project: DockerReport.Project

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(verbatim: project.name.isEmpty ? L("Other containers") : project.name)
                .font(Dot.row).lineLimit(1)
            Spacer(minLength: 4)
            if project.unhealthy > 0 {
                Text(L("\(project.unhealthy) unhealthy")).font(Dot.small).foregroundStyle(Theme.over)
            }
            Text(verbatim: "\(project.running)/\(project.containers)").font(Dot.rowValue).foregroundStyle(Dot.ink2)
        }
        .padding(.vertical, 6)
    }

    private var color: Color {
        if project.unhealthy > 0 { return Theme.over }
        return project.running == project.containers ? Theme.live : Dot.ink2
    }
}
