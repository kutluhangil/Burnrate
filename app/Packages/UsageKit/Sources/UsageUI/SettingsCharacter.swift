import SwiftUI

/// The menu bar character, its colour and the end-of-turn sound.
struct CharacterTab: View {
    @Bindable var prefs: Preferences
    let shown: Bool

    var body: some View {
        SettingsCard(icon: "figure.walk", title: L("Character")) {
            HStack {
                Spacer()
                SpritePreview(kind: prefs.character, color: prefs.characterColor)
                Spacer()
            }
            .padding(.vertical, 4)
            SettingsRow(label: L("Character")) {
                PillPicker(selection: $prefs.character,
                           options: [(.bit, "Bit"), (.orbit, L("Orbit")), (.bars, L("Bars")), (.none, L("None"))])
            }
            SettingsRow(label: L("Colour"), last: true) {
                PillPicker(selection: $prefs.characterColor,
                           options: [(.provider, L("Follows the working AI")), (.monochrome, L("Menu bar colour"))])
            }
        }
        .reveal(1, shown: shown)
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
        .reveal(2, shown: shown)
    }
}

/// Live preview of the character walking, then idle and hopping.
private struct SpritePreview: View {
    let kind: Mascot
    let color: CharacterColor

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let cycle = t.truncatingRemainder(dividingBy: 6)
            let working = cycle < 4
            let hop = (4..<4.5).contains(cycle) ? (cycle - 4) / 0.5 : 0
            let accent = color == .provider ? Theme.providerNSColor("claude") : NSColor.white
            let state = SpriteState(phase: (t / 0.7).truncatingRemainder(dividingBy: 1), hop: hop,
                                    working: working, accent: accent)
            Image(nsImage: MenuBarRenderer.image(kind: kind == .none ? .bit : kind, state: state, text: nil))
                .resizable()
                .interpolation(.none)
                .frame(width: 54, height: 54)
                .padding(10)
                .background(Theme.chipFill.opacity(0.6), in: .rect(cornerRadius: 12, style: .continuous))
                .opacity(kind == .none ? 0.3 : 1)
                .animation(.smooth(duration: 0.25), value: kind)
        }
    }
}
