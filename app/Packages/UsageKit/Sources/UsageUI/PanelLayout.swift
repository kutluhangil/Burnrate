import Foundation

/// A box on the panel's Overview page. The user puts them in order and hides the ones they do not
/// want in Settings › Layout, the way apps are arranged on a phone's home screen.
public enum PanelTile: String, CaseIterable, Sendable, Identifiable {
    case cost, limits, tokens, active, spend, tools, projects, sessions, mac, docker, coverage

    public var id: String { rawValue }

    /// Half-width boxes sit two to a row when they follow each other.
    var half: Bool { self == .tokens || self == .active }

    /// Off until the user adds them, so a new panel stays short.
    static let hiddenByDefault: Set<PanelTile> = [.projects, .docker, .coverage]

    var title: String {
        switch self {
        case .cost: L("Cost")
        case .limits: L("Limits")
        case .tokens: L("Tokens")
        case .active: L("Active time")
        case .spend: L("Spend")
        case .tools: L("Tools")
        case .projects: L("Projects")
        case .sessions: L("Sessions")
        case .mac: L("Mac")
        case .docker: L("Docker")
        case .coverage: L("Log coverage")
        }
    }

    var icon: String {
        switch self {
        case .cost: "dollarsign.circle"
        case .limits: "gauge.with.dots.needle.67percent"
        case .tokens: "number"
        case .active: "clock"
        case .spend: "chart.bar"
        case .tools: "square.stack.3d.up"
        case .projects: "folder"
        case .sessions: "list.bullet"
        case .mac: "cpu"
        case .docker: "shippingbox"
        case .coverage: "doc.text.magnifyingglass"
        }
    }

    /// A stored order, read back: unknown names dropped, boxes added since put where they belong.
    static func order(from stored: [String]?) -> [PanelTile] {
        var order = (stored ?? []).compactMap(PanelTile.init(rawValue:))
        order = order.enumerated().filter { i, t in !order[..<i].contains(t) }.map(\.element)
        for tile in allCases where !order.contains(tile) {
            let before = allCases[..<allCases.firstIndex(of: tile)!].last { order.contains($0) }
            order.insert(tile, at: before.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
        return order
    }

    /// Visible boxes in rows: two half-width boxes in a row share it, everything else has its own.
    static func rows(_ tiles: [PanelTile]) -> [[PanelTile]] {
        var rows: [[PanelTile]] = []
        for tile in tiles {
            if tile.half, let last = rows.last, last.count == 1, last[0].half {
                rows[rows.count - 1].append(tile)
            } else {
                rows.append([tile])
            }
        }
        return rows
    }
}
