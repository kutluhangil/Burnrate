import SwiftUI
import UsageCore

// MARK: Sessions

/// Open sessions, as in Claude Status Bar's "Sessions" menu: working ones first, then the ones
/// waiting for you (listed for 10 minutes). A row opens to show the tool and its times. Only
/// counters and names: no prompt text is read.
struct SessionsSection: View {
    let sessions: [LiveSession]
    @State private var open: Set<String> = []
    @State private var more = false

    /// Rows shown folded, and the most shown unfolded.
    static let folded = 3
    static let most = 10

    private var sorted: [LiveSession] {
        sessions.sorted { a, b in a.isWorking != b.isWorking ? a.isWorking : a.lastEventAt > b.lastEventAt }
    }

    var body: some View {
        Tile(title: L("Sessions"), chip: String(sessions.count)) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 9) {
                    ForEach(sorted.prefix(more ? Self.most : Self.folded)) { s in
                        SessionRow(session: s, now: context.date, open: open.contains(s.id))
                            .contentShape(Rectangle())
                            .onTapGesture { toggle(s.id) }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    if sessions.count > Self.folded { moreButton }
                }
            }
        }
    }

    /// "4 more ⌄" folded, "Fewer ⌃" unfolded; past ten, how many are left out.
    private var moreButton: some View {
        let hidden = min(sessions.count, Self.most) - Self.folded
        return Button {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { more.toggle() }
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: more ? L("Fewer") : L("\(String(hidden)) more"))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .rotationEffect(.degrees(more ? 180 : 0))
                Spacer(minLength: 4)
                if more && sessions.count > Self.most {
                    Text(verbatim: L("+\(String(sessions.count - Self.most)) not shown"))
                }
            }
            .font(Theme.small)
            .foregroundStyle(Theme.secondary)
            .padding(.top, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(more ? L("Show fewer sessions") : L("Show \(String(hidden)) more sessions"))
    }

    private func toggle(_ id: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            if open.contains(id) { open.remove(id) } else { open.insert(id) }
        }
    }
}

private struct SessionRow: View {
    let session: LiveSession
    let now: Date
    let open: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                StatusDot(working: session.isWorking, color: Theme.providerColor(session.provider))
                HStack(spacing: 4) {
                    Text(verbatim: session.project).font(Theme.row).lineLimit(1).truncationMode(.middle)
                        .layoutPriority(1)
                    if let branch = session.branch, !branch.isEmpty {
                        Text(verbatim: "· " + branch).font(Theme.row).foregroundStyle(Theme.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text(verbatim: SessionRow.clientLabel(session)).font(Theme.row).foregroundStyle(Theme.secondary)
                    .lineLimit(1).fixedSize()
                Text(verbatim: elapsed)
                    .font(Theme.rowValue)
                    .foregroundStyle(session.isWorking ? Theme.ink : Theme.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            if open {
                VStack(alignment: .leading, spacing: 3) {
                    detail(L("Tool"), Theme.providerName(session.provider))
                    detail(L("Started"), session.startedAt.formatted(date: .omitted, time: .shortened))
                    detail(L("Last activity"), session.lastEventAt.formatted(.relative(presentation: .named)))
                }
                .font(Theme.small)
                .padding(.leading, 15)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    /// Working: how long this turn has run. Waiting: how long it has been quiet.
    private var elapsed: String {
        let from = session.isWorking ? session.startedAt : session.lastEventAt
        let text = Format.duration(Int64(max(0, now.timeIntervalSince(from))), hour: L("h"), minute: L("m"))
        return session.isWorking ? text : L("idle \(text)")
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: label).foregroundStyle(Theme.tertiary).frame(width: 82, alignment: .leading)
            Text(verbatim: value).foregroundStyle(Theme.secondary).lineLimit(1)
        }
    }

    /// "CLI", "VS Code"… from how the tool was started; the tool's name when it does not say.
    static func clientLabel(_ s: LiveSession) -> String {
        guard let client = s.client?.lowercased(), !client.isEmpty else { return Theme.providerName(s.provider) }
        if client == "cli" { return "CLI" }
        if client.contains("vscode") { return "VS Code" }
        if client.contains("jetbrains") { return "JetBrains" }
        if client.contains("desktop") { return "Desktop" }
        if client.contains("sdk") { return "SDK" }
        if client.contains("web") { return "Web" }
        return client.replacingOccurrences(of: "claude-", with: "").capitalized
    }
}

/// A dot in the tool's colour; while working it glows and sends out a pulse ring.
private struct StatusDot: View {
    let working: Bool
    let color: Color
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if working {
                Circle().stroke(color, lineWidth: 1.2)
                    .scaleEffect(pulse ? 2.4 : 1)
                    .opacity(pulse ? 0 : 0.8)
            }
            Circle().fill(working ? color : color.opacity(0.7))
                .shadow(color: working ? color.opacity(0.9) : .clear, radius: 3)
        }
        .frame(width: 6, height: 6)
        .onChange(of: working, initial: true) { _, on in
            pulse = false
            guard on, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityLabel(working ? L("Working") : L("Idle"))
    }
}

// MARK: Placeholder and footer

struct Placeholder: View {
    let scanning: Bool
    let problem: String?

    var body: some View {
        VStack(spacing: 8) {
            if let problem, !scanning {
                Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(Dot.sandInk2)
                Text(verbatim: problem).font(Theme.caption).foregroundStyle(Dot.sandInk2)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView().controlSize(.small)
                Text(L("Reading your logs…")).font(Theme.caption).foregroundStyle(Dot.sandInk2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 160)
    }
}

struct Footer: View {
    let store: UsageStore
    let actions: PanelActions
    let copyImage: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            if let last = store.lastUpdate {
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Label(last.formatted(.relative(presentation: .named)), systemImage: "arrow.clockwise")
                }
                .font(Theme.small)
                .foregroundStyle(Dot.sandInk2)
            }
            Spacer()
            Menu {
                Button(L("Refresh"), systemImage: "arrow.clockwise", action: actions.refresh)
                    .keyboardShortcut("r")
                Button(L("Copy as Image"), systemImage: "photo", action: copyImage)
                Divider()
                Button(L("Export CSV…"), systemImage: "tablecells") { actions.export("csv") }
                Button(L("Export JSON…"), systemImage: "curlybraces") { actions.export("json") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 12, weight: .semibold))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .foregroundStyle(Dot.sandInk2)
            .frame(width: 26, height: 22)
            .help(L("More"))
            FooterButton(icon: "rectangle.grid.2x2", label: L("Dashboard"), action: actions.openDashboard)
                .keyboardShortcut("d")
            FooterButton(icon: "gearshape", label: L("Settings"), action: actions.openSettings)
            FooterButton(icon: "power", label: L("Quit"), action: actions.quit)
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }
}

struct FooterButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 22)
                .foregroundStyle(hover ? Dot.sandInk : Dot.sandInk2)
                .background(Color.black.opacity(hover ? 0.08 : 0), in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}
