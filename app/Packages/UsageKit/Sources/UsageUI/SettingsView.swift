import ServiceManagement
import SwiftUI
import UsageCore

/// Settings window: General, Providers, Character, Plans.
public struct SettingsView: View {
    @Bindable var prefs: Preferences
    let store: UsageStore
    let rescan: () -> Void

    public init(prefs: Preferences, store: UsageStore, rescan: @escaping () -> Void) {
        self.prefs = prefs
        self.store = store
        self.rescan = rescan
    }

    public var body: some View {
        TabView {
            Tab(L("General"), systemImage: "gearshape") { GeneralTab(prefs: prefs, rescan: rescan) }
            Tab(L("Providers"), systemImage: "square.stack.3d.up") { ProvidersTab(prefs: prefs, store: store) }
            Tab(L("Character"), systemImage: "figure.walk") { CharacterTab(prefs: prefs) }
            Tab(L("Plans"), systemImage: "creditcard") { PlansTab(prefs: prefs) }
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralTab: View {
    @Bindable var prefs: Preferences
    let rescan: () -> Void
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var confirmRescan = false

    var body: some View {
        Form {
            Picker(L("Menu bar text"), selection: $prefs.menuText) {
                Text(L("None")).tag(MenuText.none)
                Text(L("Today's cost")).tag(MenuText.todayCost)
                Text(L("This week's cost")).tag(MenuText.weekCost)
                Text(L("Today's tokens")).tag(MenuText.todayTokens)
            }
            Picker(L("Panel opens on"), selection: $prefs.defaultPeriod) {
                ForEach(Snapshot.periodIDs, id: \.self) { Text(periodName($0)).tag($0) }
            }
            Picker(L("Language"), selection: $prefs.language) {
                Text(L("System")).tag(AppLanguage.system)
                Text(verbatim: "English").tag(AppLanguage.en)
                Text(verbatim: "Türkçe").tag(AppLanguage.tr)
            }
            .help(L("Takes effect after restarting the app."))
            Toggle(L("Launch at login"), isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            Section {
                Toggle(L("Update prices daily from models.dev"), isOn: $prefs.refreshPrices)
                LabeledContent(L("Usage ledger")) {
                    Button(L("Rescan all logs…")) { confirmRescan = true }
                }
            } footer: {
                Text(L("Logs are read on this Mac only. The price list is the only download, and it can be turned off."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(L("Rescan all logs?"), isPresented: $confirmRescan) {
            Button(L("Rescan"), role: .destructive, action: rescan)
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("The ledger is rebuilt from the logs on disk. Days whose logs were deleted are lost."))
        }
    }
}

private struct ProvidersTab: View {
    @Bindable var prefs: Preferences
    let store: UsageStore

    var body: some View {
        Form {
            Section {
                ForEach(Theme.providerIDs, id: \.self) { id in
                    Toggle(isOn: Binding(
                        get: { !prefs.disabledProviders.contains(id) },
                        set: { on in
                            if on { prefs.disabledProviders.remove(id) } else { prefs.disabledProviders.insert(id) }
                        })) {
                        HStack(spacing: 8) {
                            Circle().fill(Theme.providerColor(id)).frame(width: 8, height: 8)
                            Text(verbatim: Theme.providerName(id))
                            Spacer()
                            Text(status(id)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text(L("Only token counts and timestamps are read, never prompts or replies."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func status(_ id: String) -> String {
        if let problem = store.problems[id] { return problem }
        switch store.snapshot?.coverage.sources[id] {
        case "ok": return L("Found")
        case "missing": return L("Not installed")
        case "disabled": return L("Off")
        case let other?: return other
        case nil: return ""
        }
    }
}

private struct CharacterTab: View {
    @Bindable var prefs: Preferences

    var body: some View {
        Form {
            Picker(L("Character"), selection: $prefs.character) {
                Text(verbatim: "Bit").tag(Mascot.bit)
                Text(L("Orbit")).tag(Mascot.orbit)
                Text(L("Bars")).tag(Mascot.bars)
                Text(L("None")).tag(Mascot.none)
            }
            .pickerStyle(.segmented)
            SpritePreview(kind: prefs.character, color: prefs.characterColor)
                .frame(maxWidth: .infinity)
            Picker(L("Colour"), selection: $prefs.characterColor) {
                Text(L("Follows the working AI")).tag(CharacterColor.provider)
                Text(L("Menu bar colour")).tag(CharacterColor.monochrome)
            }
            Picker(L("Sound when a turn ends"), selection: $prefs.sound) {
                Text(L("Off")).tag(CompletionSound.off)
                Text(L("Every turn")).tag(CompletionSound.everyTurn)
                Text(L("Turns longer than 2 minutes")).tag(CompletionSound.longTurns)
            }
        }
        .formStyle(.grouped)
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
            let accent = color == .provider ? Theme.providerNSColor("claude") : NSColor.labelColor
            let state = SpriteState(phase: (t / 0.7).truncatingRemainder(dividingBy: 1), hop: hop,
                                    working: working, accent: accent)
            Image(nsImage: MenuBarRenderer.image(kind: kind == .none ? .bit : kind, state: state, text: nil))
                .resizable()
                .interpolation(.none)
                .frame(width: 54, height: 54)
                .padding(8)
                .opacity(kind == .none ? 0.3 : 1)
        }
    }
}

private struct PlansTab: View {
    @Bindable var prefs: Preferences
    private let plans: [(id: String, name: String)] = [("claude", "Claude"), ("codex", "ChatGPT"), ("antigravity", "Google AI")]

    var body: some View {
        Form {
            Section {
                ForEach(plans, id: \.id) { plan in
                    LabeledContent(plan.name) {
                        TextField(value: Binding(
                            get: { prefs.subscriptions[plan.id] ?? 0 },
                            set: { prefs.subscriptions[plan.id] = $0 > 0 ? $0 : nil }),
                                  format: .currency(code: "USD")) { Text(verbatim: plan.name) }
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                    }
                }
            } footer: {
                Text(L("Monthly fees you pay. The panel compares them with the API value of your usage."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
