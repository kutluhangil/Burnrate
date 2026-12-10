import SwiftUI
import UsageCore

/// The menu bar character, live working text and the end-of-turn sound.
struct CharacterTab: View {
    @Bindable var prefs: Preferences
    let shown: Bool

    private var showCharacter: Binding<Bool> {
        Binding(
            get: { prefs.character != .none },
            set: { prefs.character = $0 ? .claude : .none }
        )
    }

    var body: some View {
        SettingsCard(icon: "figure.walk", title: L("Character")) {
            HStack {
                Spacer()
                SpritePreview(
                    kind: prefs.character,
                    showText: prefs.showWorkingText,
                    showTimer: prefs.showWorkingTimer,
                    smooth: prefs.smoothCharacter,
                    language: prefs.language
                )
                Spacer()
            }
            .padding(.vertical, 6)
            Rectangle().fill(Theme.tileStroke).frame(height: 0.5)
            SettingsRow(label: L("Show in menu bar")) {
                Toggle("", isOn: showCharacter).toggleStyle(.switch).controlSize(.small)
            }
            SettingsRow(label: L("Smooth animation"),
                        detail: L("Every frame; uses more CPU, most with several displays"), last: true) {
                Toggle("", isOn: $prefs.smoothCharacter).toggleStyle(.switch).controlSize(.small)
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

/// Live preview alternating between the working animation and the sleeping idle animation.
private struct SpritePreview: View {
    let kind: Mascot
    let showText: Bool
    let showTimer: Bool
    let smooth: Bool
    let language: AppLanguage

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let working = t.truncatingRemainder(dividingBy: 8) < 4
            let clip = MenuBarSprites.clipInfo(working: working, provider: "claude")
            let duration = Double(clip.frames) / clip.fps
            // Shows the frames the menu bar shows: held for the stride, like the real item.
            let step = MenuBarSprites.stride(working: working, smooth: smooth) / clip.fps
            let phase = ((floor(t / step) * step) / duration).truncatingRemainder(dividingBy: 1)
            let state = SpriteState(phase: phase, working: working, provider: "claude")
            let img = MenuBarRenderer.previewImage(kind: kind, state: state, height: 44)
            let previewStart = Date(timeIntervalSinceReferenceDate: floor(t / 60) * 60)
            let previewLabel = working ? WorkingStatus.menuLabel(
                base: "$10.60",
                startedAt: previewStart,
                now: context.date,
                options: WorkingStatus.Options(showText: showText, showTimer: showTimer, language: language)
            ) : "$10.60"

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(nsImage: img)
                        .frame(width: img.size.width, height: 44)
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

                Chip(
                    text: working ? L("Working") : L("Idle"),
                    color: working ? Theme.providerColor("claude") : Theme.secondary
                )
            }
        }
    }
}
