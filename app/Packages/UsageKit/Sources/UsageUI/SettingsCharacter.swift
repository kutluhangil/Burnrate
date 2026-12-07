import SwiftUI
import UsageCore

/// The menu bar character, its colour, live working text and the end-of-turn sound.
struct CharacterTab: View {
    @Bindable var prefs: Preferences
    let shown: Bool

    private var options: [(value: Mascot, label: String)] {
        [
            (.auto, L("Auto")),
            (.bit, "Bit"),
            (.unicode, "Unicode"),
            (.helix, L("Helix")),
            (.levitate, L("Levitate")),
            (.spark, L("Spark")),
            (.orbit, L("Orbit")),
            (.bars, L("Bars")),
            (.none, L("None")),
        ]
    }

    var body: some View {
        SettingsCard(icon: "figure.walk", title: L("Character")) {
            HStack {
                Spacer()
                SpritePreview(
                    kind: prefs.character,
                    color: prefs.characterColor,
                    showText: prefs.showWorkingText,
                    showTimer: prefs.showWorkingTimer,
                    language: prefs.language
                )
                Spacer()
            }
            .padding(.vertical, 4)
            MascotGridPicker(selection: $prefs.character, options: options)
                .padding(.vertical, 6)
            Rectangle().fill(Theme.tileStroke).frame(height: 0.5)
            SettingsRow(label: L("Colour"), last: true) {
                PillPicker(selection: $prefs.characterColor,
                           options: [(.provider, L("Follows the working AI")), (.monochrome, L("Menu bar colour"))])
            }
        }
        .reveal(1, shown: shown)

        SettingsCard(icon: "text.bubble.fill", title: L("While working")) {
            SettingsRow(label: L("Show status words"),
                        detail: L("Playful thinking words next to the menu bar text")) {
                Toggle("", isOn: $prefs.showWorkingText).toggleStyle(.switch).controlSize(.small)
            }
            SettingsRow(label: L("Show elapsed timer"),
                        detail: L("Live turn timer while an AI is working"), last: true) {
                Toggle("", isOn: $prefs.showWorkingTimer).toggleStyle(.switch).controlSize(.small)
            }
        }
        .reveal(2, shown: shown)

        SettingsCard(icon: "speaker.wave.2.fill", title: L("Sound when a turn ends")) {
            SettingsRow(label: L("Play"), last: true) {
                Picker(L("Sound when a turn ends"), selection: $prefs.sound) {
                    Text(L("Off")).tag(CompletionSound.off)
                    Text(L("Every turn")).tag(CompletionSound.everyTurn)
                    Text(L("Turns longer than 2 minutes")).tag(CompletionSound.longTurns)
                }
                .fixedSize()
            }
        }
        .reveal(3, shown: shown)
    }
}

private struct MascotGridPicker: View {
    @Binding var selection: Mascot
    let options: [(value: Mascot, label: String)]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(options, id: \.value) { option in
                Button {
                    withAnimation(.spring(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(verbatim: option.label)
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .foregroundStyle(selection == option.value ? Theme.ink : Theme.secondary)
                        .background {
                            if selection == option.value {
                                Capsule().fill(Theme.chipFill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.tileFill, in: .rect(cornerRadius: 12, style: .continuous))
    }
}

/// Live preview of the character walking (or cycling providers in Auto mode), then idle and hopping.
private struct SpritePreview: View {
    let kind: Mascot
    let color: CharacterColor
    let showText: Bool
    let showTimer: Bool
    let language: AppLanguage

    private static let autoProviders = ["claude", "codex", "antigravity", "gemini"]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let provider = kind == .auto ? Self.autoProviders[Int(t / 2.2) % Self.autoProviders.count] : "claude"
            let cycle = t.truncatingRemainder(dividingBy: 6)
            let working = kind == .auto ? true : cycle < 4
            let hop = kind != .auto && (4..<4.5).contains(cycle) ? (cycle - 4) / 0.5 : 0
            let accent = color == .provider ? Theme.providerNSColor(provider) : NSColor.white
            let rawPhase = (t / 0.8).truncatingRemainder(dividingBy: 1)
            let resolved = kind.resolved(for: provider)
            let phase: Double = switch resolved {
            case .bit: (rawPhase * 4).rounded(.down) / 4
            case .unicode: (rawPhase * 10).rounded(.down) / 10
            default: rawPhase
            }
            let state = SpriteState(phase: phase, hop: hop, working: working, accent: accent, provider: provider)
            let previewStart = Date(timeIntervalSinceReferenceDate: floor(t / 60) * 60)
            let previewLabel = working ? WorkingStatus.menuLabel(
                base: "$10.60",
                startedAt: previewStart,
                now: context.date,
                options: WorkingStatus.Options(showText: showText, showTimer: showTimer, language: language)
            ) : "$10.60"

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(nsImage: MenuBarRenderer.image(kind: kind == .none ? .bit : kind, state: state, text: nil))
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 44, height: 44)
                    if let previewLabel {
                        Text(verbatim: previewLabel)
                            .font(.system(size: 12, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.chipFill.opacity(0.6), in: .rect(cornerRadius: 12, style: .continuous))
                .opacity(kind == .none ? 0.3 : 1)
                .animation(.smooth(duration: 0.25), value: kind)

                if kind == .auto {
                    Chip(text: "\(Theme.providerName(provider)) · \(label(for: resolved))",
                         color: Theme.providerColor(provider))
                }
            }
        }
    }

    private func label(for mascot: Mascot) -> String {
        switch mascot {
        case .unicode: "Unicode"
        case .helix: L("Helix")
        case .levitate: L("Levitate")
        case .spark: L("Spark")
        default: mascot.rawValue.capitalized
        }
    }
}
