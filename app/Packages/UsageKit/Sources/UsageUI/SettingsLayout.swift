import SwiftUI

/// Settings › Layout: the Overview page as a small sand board. Like a phone's home screen, press and
/// hold (or Edit) to make the boxes wiggle, drag one to move it, the minus takes it off the panel and
/// the plus in the shelf puts it back. Changes reach an open panel at once.
struct LayoutTab: View {
    @Bindable var prefs: Preferences
    let shown: Bool
    @State private var editing = false

    var body: some View {
        Tile(icon: "square.grid.2x2", title: L("Overview boxes")) {
            HStack(alignment: .top, spacing: 18) {
                LayoutBoard(prefs: prefs, editing: $editing)
                VStack(alignment: .leading, spacing: 12) {
                    Text(editing ? L("Drag a box to move it. The minus takes it off the panel.")
                         : L("Press and hold a box, or click Edit, to arrange the panel."))
                        .font(Theme.small)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { editing.toggle() }
                    } label: {
                        Label(editing ? L("Done") : L("Edit"), systemImage: editing ? "checkmark" : "hand.draw")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Dot.sandInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Dot.sand, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(Theme.tileStroke).frame(height: 0.5)
                    Text(L("Off the panel")).font(Theme.caption).foregroundStyle(Theme.secondary)
                    Shelf(prefs: prefs)
                    Spacer(minLength: 0)
                    Button(L("Default layout")) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { prefs.resetLayout() }
                    }
                    .controlSize(.small)
                    .disabled(prefs.panelOrder == PanelTile.allCases && prefs.hiddenTiles == PanelTile.hiddenByDefault)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .reveal(1, shown: shown)
        Text(L("Boxes with nothing to show step aside on their own: Limits before a first reading, Docker where it is not installed."))
            .font(Theme.small)
            .foregroundStyle(Dot.sandInk2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .reveal(2, shown: shown)
    }
}

/// The panel in miniature: sand, the boxes in rows, the dragged one under the pointer.
private struct LayoutBoard: View {
    @Bindable var prefs: Preferences
    @Binding var editing: Bool
    @State private var frames: [PanelTile: CGRect] = [:]
    @State private var dragging: PanelTile?
    /// Where the pointer took hold of the dragged box, from its corner.
    @State private var grab: CGSize = .zero
    @State private var pointer: CGPoint = .zero

    static let width: CGFloat = 248

    var body: some View {
        VStack(spacing: 7) {
            ForEach(PanelTile.rows(prefs.visibleTiles), id: \.self) { row in
                HStack(spacing: 7) {
                    ForEach(row) { tile in box(tile) }
                }
            }
            if prefs.visibleTiles.isEmpty {
                Text(L("Empty: add boxes from the shelf."))
                    .font(Theme.small).foregroundStyle(Dot.sandInk2)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .padding(10)
        .frame(width: Self.width)
        .coordinateSpace(.named("board"))
        .background(SandBackground().clipShape(.rect(cornerRadius: 18, style: .continuous)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5))
    }

    private func box(_ tile: PanelTile) -> some View {
        let lifted = dragging == tile
        return MiniTile(tile: tile, editing: editing, lifted: lifted) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { prefs.setShown(tile, false) }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("board")) } action: { frames[tile] = $0 }
        .offset(lifted ? offset(for: tile) : .zero)
        .zIndex(lifted ? 1 : 0)
        .gesture(drag(tile), including: editing ? .all : .subviews)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            guard !editing else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { editing = true }
        })
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tile.title)
        .accessibilityActions {
            Button(L("Move up")) { move(tile, by: -1) }
            Button(L("Move down")) { move(tile, by: 1) }
            Button(L("Remove from the panel")) { prefs.setShown(tile, false) }
        }
    }

    /// The dragged box sits where the pointer holds it, wherever its slot has moved to.
    private func offset(for tile: PanelTile) -> CGSize {
        guard let frame = frames[tile] else { return .zero }
        return CGSize(width: pointer.x - grab.width - frame.minX, height: pointer.y - grab.height - frame.minY)
    }

    private func drag(_ tile: PanelTile) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("board"))
            .onChanged { value in
                if dragging != tile, let frame = frames[tile] {
                    grab = CGSize(width: value.startLocation.x - frame.minX, height: value.startLocation.y - frame.minY)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { dragging = tile }
                }
                pointer = value.location
                let hit = frames.first { $0.key != tile && prefs.isShown($0.key) && $0.value.contains(value.location) }
                guard let target = hit?.key else { return }
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { reorder(tile, onto: target) }
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dragging = nil }
            }
    }

    private func reorder(_ tile: PanelTile, onto target: PanelTile) {
        var order = prefs.panelOrder
        guard let from = order.firstIndex(of: tile), let to = order.firstIndex(of: target) else { return }
        order.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
        prefs.panelOrder = order
    }

    /// Moves a box past the next visible one, for VoiceOver.
    private func move(_ tile: PanelTile, by step: Int) {
        let visible = prefs.visibleTiles
        guard let i = visible.firstIndex(of: tile), visible.indices.contains(i + step) else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { reorder(tile, onto: visible[i + step]) }
    }
}

/// A box on the board: glass with its icon and name and a hint of what it shows. It wiggles while
/// editing and lifts while dragged.
private struct MiniTile: View {
    let tile: PanelTile
    let editing: Bool
    let lifted: Bool
    let remove: () -> Void
    @State private var wiggle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: tile.icon).font(.system(size: 9, weight: .medium))
                Text(verbatim: tile.title).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .font(.system(size: 10.5))
            .foregroundStyle(Dot.ink2)
            if let sample {
                DotMatrixText(text: sample, dot: 2)
            } else {
                hint
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .background(Dot.glass, in: .rect(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Dot.hairline, lineWidth: 0.5))
        .environment(\.colorScheme, .dark)
        .overlay(alignment: .topLeading) {
            if editing {
                Button(action: remove) {
                    Image(systemName: "minus")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(Dot.sandInk)
                        .frame(width: 16, height: 16)
                        .background(Dot.sand, in: .circle)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.2), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .offset(x: -5, y: -5)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(L("Remove \(tile.title)"))
            }
        }
        .shadow(color: Dot.shadow.opacity(lifted ? 0.9 : 0.5), radius: lifted ? 12 : 5, y: lifted ? 10 : 4)
        .scaleEffect(lifted ? 1.06 : 1)
        .rotationEffect(.degrees(editing && !lifted && !reduceMotion ? (wiggle ? 1.1 : -1.1) : 0))
        .onChange(of: editing, initial: true) { _, on in
            wiggle = false
            guard on, !reduceMotion else { return }
            // Each box starts at its own moment, so the wiggle is not in lockstep.
            let delay = Double((PanelTile.allCases.firstIndex(of: tile) ?? 0) % 5) * 0.03
            withAnimation(.easeInOut(duration: 0.14).repeatForever(autoreverses: true).delay(delay)) { wiggle = true }
        }
        .contentShape(.rect)
    }

    /// A sketch of what the box shows, for boxes without a number.
    @ViewBuilder private var hint: some View {
        switch tile {
        case .spend:
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(Array([0.5, 0.8, 0.35, 0.6, 1, 0.45, 0.7].enumerated()), id: \.offset) { i, h in
                    RoundedRectangle(cornerRadius: 1).fill(Dot.ink.opacity(i == 6 ? 0.9 : 0.4)).frame(width: 9, height: 14 * h)
                }
            }
        case .tools, .sessions, .projects:
            VStack(alignment: .leading, spacing: 4) {
                ForEach(0..<(tile == .projects ? 1 : 2), id: \.self) { i in
                    HStack(spacing: 4) {
                        Circle().fill(tile == .projects ? Dot.ink2 : Theme.providerColor(i == 0 ? "claude" : "antigravity"))
                            .frame(width: 4, height: 4)
                        Capsule().fill(Dot.ink.opacity(0.35)).frame(width: 46, height: 3)
                        Spacer(minLength: 0)
                        Capsule().fill(Dot.ink.opacity(0.2)).frame(width: 22, height: 3)
                    }
                }
            }
        default:
            EmptyView()
        }
    }

    /// The box's height on the board, roughly in step with the panel.
    private var height: CGFloat {
        switch tile {
        case .cost, .mac: 58
        case .limits, .spend: 50
        case .tokens, .active, .tools, .sessions: 46
        case .projects: 40
        case .docker: 34
        case .coverage: 28
        }
    }

    private var sample: String? {
        switch tile {
        case .cost: "$23"
        case .limits: "5%"
        case .tokens: "67M"
        case .active: "1:34"
        case .mac: "26%"
        default: nil
        }
    }
}

/// Boxes off the panel, each with a plus that puts it back where it was in the order.
private struct Shelf: View {
    @Bindable var prefs: Preferences

    var body: some View {
        let hidden = prefs.panelOrder.filter { !prefs.isShown($0) }
        if hidden.isEmpty {
            Text(L("Everything is on the panel.")).font(Theme.small).foregroundStyle(Theme.tertiary)
        } else {
            FlowRow(spacing: 6) {
                ForEach(hidden) { tile in
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { prefs.setShown(tile, true) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus").font(.system(size: 8, weight: .heavy))
                            Image(systemName: tile.icon).font(.system(size: 9))
                            Text(verbatim: tile.title)
                        }
                        .font(.system(size: 11))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Theme.chipFill, in: .capsule)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("Add \(tile.title)"))
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
    }
}

/// Lays chips out left to right, wrapping to a new line when the row is full.
private struct FlowRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(width: width, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        var i = 0
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for _ in 0..<row.count {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: .init(size))
                x += size.width + spacing
                i += 1
            }
        }
    }

    private struct Row {
        var count: Int, y: CGFloat, width: CGFloat, height: CGFloat
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var count = 0, x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if count > 0, x + size.width > width {
                rows.append(Row(count: count, y: y, width: x - spacing, height: height))
                y += height + spacing
                count = 0; x = 0; height = 0
            }
            count += 1
            x += size.width + spacing
            height = max(height, size.height)
        }
        if count > 0 { rows.append(Row(count: count, y: y, width: x - spacing, height: height)) }
        return rows
    }
}
