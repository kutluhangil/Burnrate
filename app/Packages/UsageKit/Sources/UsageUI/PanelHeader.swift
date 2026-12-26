import MacMonitor
import SwiftUI
import UsageCore

/// The panel's top line: "Burnrate" with today's date (or the working tool and project) on the
/// sand, the Keep Awake cup, a small terminal typing the panel's numbers, and a glass pill that says Working or Idle.
struct PanelHeader: View {
    let working: LiveSession?
    var terminal: [TermLine] = []
    var keepAwake: KeepAwake?

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Burnrate").font(Dot.title).foregroundStyle(Dot.sandInk)
                Group {
                    if let working {
                        // The tool shows in the status pill's colour and the tabs; the project is what fits here.
                        Text(verbatim: Theme.projectName(working.project))
                    } else {
                        Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    }
                }
                .font(Dot.label)
                .foregroundStyle(Dot.sandInk2)
                .lineLimit(1)
                .truncationMode(.middle)
                .contentTransition(.opacity)
            }
            .layoutPriority(1)
            if let keepAwake { KeepAwakeButton(keepAwake: keepAwake) }
            Spacer(minLength: 0)
            if !terminal.isEmpty {
                TerminalPill(lines: terminal, cursor: working.map { Theme.providerColor($0.provider) } ?? Dot.orange)
            }
            StatusPill(working: working)
        }
        .padding(.horizontal, 4)
        .animation(.smooth(duration: 0.35), value: working?.id)
    }
}

/// Black glass pill: the working tool's dot, lit and breathing, or a grey dot when idle.
private struct StatusPill: View {
    let working: LiveSession?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = working.map { Theme.providerColor($0.provider) } ?? Dot.ink2
        HStack(spacing: 6) {
            Breathing(active: working != nil && !reduceMotion, duration: 1.4, curve: .reversing) { bright in
                Circle().fill(color).frame(width: 6, height: 6)
                    .shadow(color: working == nil ? .clear : color.opacity(0.4 + 0.55 * bright), radius: 4)
            }
            Text(working == nil ? L("Idle") : L("Working")).font(.system(size: 11))
        }
        .foregroundStyle(Dot.ink)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .fixedSize()
        .background(Dot.glass, in: .capsule)
    }
}
