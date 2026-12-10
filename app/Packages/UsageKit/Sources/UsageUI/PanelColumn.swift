import SwiftUI

extension EnvironmentValues {
    /// The tallest the panel may be on this screen; the page scrolls inside it past that.
    @Entry var panelMaxHeight: CGFloat = .infinity
}

/// Marks the one subview of a `PanelColumn` that scrolls.
struct PanelScrolls: LayoutValueKey {
    static let defaultValue = false
}

/// The panel's column: what comes before the scrolling page sits at the top, what comes after it at
/// the bottom. Its natural height is everything at its own height, the page capped so the column
/// fits `maxHeight`. Given a height (the window's, while it grows or shrinks), it fills it: the
/// footer rides the bottom edge and the page takes what is left, never more than it needs.
struct PanelColumn: Layout {
    var spacing: CGFloat
    /// Between the page and what follows it.
    var bottomSpacing: CGFloat
    var maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? Theme.panelWidth
        if let height = proposal.height, height.isFinite { return CGSize(width: width, height: height) }
        let m = measure(width: width, subviews: subviews)
        return CGSize(width: width, height: m.top + m.bottom + min(m.page, m.pageCap))
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let m = measure(width: bounds.width, subviews: subviews)
        let views = Array(subviews)
        let split = views.firstIndex { $0[PanelScrolls.self] } ?? views.count
        var y = bounds.minY
        for view in views[..<split] {
            let h = view.sizeThatFits(.init(width: bounds.width, height: nil)).height
            view.place(at: CGPoint(x: bounds.minX, y: y), proposal: .init(width: bounds.width, height: h))
            y += h + spacing
        }
        guard split < views.count else { return }
        var bottom = bounds.maxY
        for view in views[(split + 1)...].reversed() {
            let h = view.sizeThatFits(.init(width: bounds.width, height: nil)).height
            bottom -= h
            view.place(at: CGPoint(x: bounds.minX, y: bottom), proposal: .init(width: bounds.width, height: h))
        }
        if split + 1 < views.count { bottom -= bottomSpacing }
        let page = max(0, min(m.page, m.pageCap, bottom - y))
        views[split].place(at: CGPoint(x: bounds.minX, y: y), proposal: .init(width: bounds.width, height: page))
    }

    /// Heights at the given width: everything above the page with its spacing, everything below it
    /// with its spacing, the page's own height, and the most the page may take.
    private struct Measure {
        var top: CGFloat, bottom: CGFloat, page: CGFloat, pageCap: CGFloat
    }

    private func measure(width: CGFloat, subviews: Subviews) -> Measure {
        let split = Array(subviews).firstIndex { $0[PanelScrolls.self] } ?? subviews.count
        let heights = subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
        let top = heights[..<split].reduce(0) { $0 + $1 + spacing }
        guard split < subviews.count else { return Measure(top: max(top - spacing, 0), bottom: 0, page: 0, pageCap: 0) }
        let after = heights[(split + 1)...]
        let bottom = after.reduce(0, +) + (after.isEmpty ? 0 : bottomSpacing)
        return Measure(top: top, bottom: bottom, page: heights[split], pageCap: max(maxHeight - top - bottom, 120))
    }
}
