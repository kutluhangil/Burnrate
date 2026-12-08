import SwiftUI
import UsageCore

// MARK: Sessions

/// Open sessions, as in Claude Status Bar's "Sessions" menu: working ones first, then the ones
/// waiting for you (listed for 10 minutes). A row opens to show the tool and its times. Only
/// counters and names: no prompt text is read.
struct SessionsSection: View {
    let sessions: [LiveSession]
    @State private var open: Set<String> = []

    private var sorted: [LiveSession] {
        sessions.sorted { a, b in a.isWorking != b.isWorking ? a.isWorking : a.lastEventAt > b.lastEventAt }
    }

    var body: some View {
        Tile(icon: "terminal.fill", title: L("Sessions"), chip: String(sessions.count), style: .night) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 8) {
                    ForEach(sorted.prefix(6)) { s in
                        SessionRow(session: s, now: context.date, open: open.contains(s.id))
                            .contentShape(Rectangle())
                            .onTapGesture { toggle(s.id) }
                    }
                }
            }
        }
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
                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.tertiary)
                    .rotationEffect(.degrees(open ? 90 : 0))
                StatusDot(working: session.isWorking, color: Theme.providerColor(session.provider))
                HStack(spacing: 4) {
                    Text(verbatim: session.project).font(Theme.row).lineLimit(1).truncationMode(.middle)
                        .layoutPriority(1)
                    if let branch = session.branch, !branch.isEmpty {
                        Text(verbatim: "·").foregroundStyle(Theme.tertiary)
                        Image(systemName: "arrow.triangle.branch").font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                        Text(verbatim: branch).font(Theme.caption).foregroundStyle(Theme.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Chip(text: SessionRow.clientLabel(session), color: session.isWorking ? Theme.aqua : nil)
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
                .padding(.leading, 27)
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

/// A dot in the tool's colour; while working it turns aqua and sends out a pulse ring.
private struct StatusDot: View {
    let working: Bool
    let color: Color
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if working {
                Circle().stroke(Theme.aqua, lineWidth: 1.2)
                    .scaleEffect(pulse ? 2.4 : 1)
                    .opacity(pulse ? 0 : 0.8)
            }
            Circle().fill(working ? Theme.aqua : color.opacity(0.75))
                .shadow(color: working ? Theme.aqua.opacity(0.9) : .clear, radius: 3)
        }
        .frame(width: 7, height: 7)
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
                Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(Theme.secondary)
                Text(verbatim: problem).font(Theme.caption).foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
            } else {
                ProgressView().controlSize(.small)
                Text(L("Reading your logs…")).font(Theme.caption).foregroundStyle(Theme.secondary)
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
                .foregroundStyle(Theme.tertiary)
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
            .foregroundStyle(Theme.secondary)
            .frame(width: 26, height: 22)
            .help(L("More"))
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
                .foregroundStyle(hover ? Theme.ink : Theme.secondary)
                .background(Theme.chipFill.opacity(hover ? 1 : 0), in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
    }
}
