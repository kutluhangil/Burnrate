import SwiftUI
import UsageCore

// MARK: Live sessions

struct LiveRow: View {
    let sessions: [LiveSession]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 5) {
                ForEach(sessions.prefix(3)) { s in
                    HStack(spacing: 6) {
                        Circle().fill(Theme.providerColor(s.provider)).frame(width: 6, height: 6)
                        Text(verbatim: Theme.providerName(s.provider)).fontWeight(.semibold)
                        Text(verbatim: "·").foregroundStyle(Theme.tertiary)
                        Text(verbatim: s.project).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(verbatim: Format.duration(Int64(max(0, context.date.timeIntervalSince(s.startedAt))),
                                                       hour: L("h"), minute: L("m")))
                            .foregroundStyle(Theme.secondary)
                        Chip(text: L("Live"), color: Theme.live)
                    }
                }
            }
            .font(Theme.caption)
            .padding(10)
            .tileBackground()
        }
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
