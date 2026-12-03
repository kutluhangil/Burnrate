import ServiceManagement
import SwiftUI
import UsageCore

/// Settings window in the panel's ember look: a sliding tab pill over cards of settings.
public struct SettingsView: View {
    @Bindable var prefs: Preferences
    let store: UsageStore
    let rescan: () -> Void
    @State private var tab = SettingsTab.general
    @State private var shown = false

    public init(prefs: Preferences, store: UsageStore, rescan: @escaping () -> Void) {
        self.prefs = prefs
        self.store = store
        self.rescan = rescan
    }

    public var body: some View {
        VStack(spacing: 14) {
            SettingsTabBar(selection: $tab).reveal(0, shown: shown)
            ScrollView {
                VStack(spacing: Theme.gap) {
                    switch tab {
                    case .general: GeneralTab(prefs: prefs, rescan: rescan, shown: shown)
                    case .money: MoneyTab(prefs: prefs, fx: store.snapshot?.fx, shown: shown)
                    case .panel: PanelTab(prefs: prefs, shown: shown)
                    case .providers: ProvidersTab(prefs: prefs, store: store, shown: shown)
                    case .character: CharacterTab(prefs: prefs, shown: shown)
                    }
                }
                .id(tab)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
                .padding(.bottom, 4)
            }
            .scrollIndicators(.never)
        }
        .padding(.horizontal, 18)
        .padding(.top, 2)
        .padding(.bottom, 16)
        .frame(width: 540, height: 520)
        .foregroundStyle(Theme.ink)
        .tint(Theme.accent)
        .background {
            ZStack {
                FrostedBackground()
                LinearGradient(stops: [.init(color: Theme.tintTop, location: 0), .init(color: Theme.tintMid, location: 0.4),
                                       .init(color: Theme.tintBottom, location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
        .animation(Theme.openSpring, value: tab)
        .task { shown = true }
    }
}

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, panel, money, providers, character
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: L("General")
        case .panel: L("Panel")
        case .money: L("Money")
        case .providers: L("Providers")
        case .character: L("Character")
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .panel: "rectangle.stack.fill"
        case .money: "creditcard.fill"
        case .providers: "square.stack.3d.up.fill"
        case .character: "figure.walk"
        }
    }
}

private struct SettingsTabBar: View {
    @Binding var selection: SettingsTab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    Label(tab.title, systemImage: tab.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .labelStyle(TabLabelStyle(active: selection == tab))
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .foregroundStyle(selection == tab ? Theme.ink : Theme.secondary)
                        .background {
                            if selection == tab {
                                Capsule().fill(Theme.chipFill).matchedGeometryEffect(id: "tab", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.tileFill))
        .overlay(Capsule().strokeBorder(Theme.tileStroke, lineWidth: 0.5))
    }
}

private struct TabLabelStyle: LabelStyle {
    let active: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(active ? Theme.accent : Theme.tertiary)
            configuration.title
        }
    }
}

// MARK: Cards and rows

/// A tile of settings with a title and an optional explanation underneath.
struct SettingsCard<Content: View>: View {
    let icon: String
    let title: String
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Tile(icon: icon, title: title) {
                VStack(spacing: 0) { content }
            }
            if let footer {
                Text(verbatim: footer)
                    .font(Theme.small)
                    .foregroundStyle(Theme.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
            }
        }
    }
}

/// One line of a card: label on the left, control on the right, hairline between lines.
struct SettingsRow<Control: View>: View {
    let label: String
    var detail: String?
    var detailColor: Color?
    var last = false
    @ViewBuilder var control: Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: label).font(Theme.row)
                    if let detail {
                        Text(verbatim: detail).font(Theme.small).foregroundStyle(detailColor ?? Theme.tertiary)
                    }
                }
                Spacer(minLength: 8)
                control.labelsHidden()
            }
            .frame(minHeight: 30)
            .padding(.vertical, 3)
            if !last { Rectangle().fill(Theme.tileStroke).frame(height: 0.5) }
        }
    }
}

/// Segmented control drawn like the period picker.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, label: String)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                Button {
                    withAnimation(.spring(duration: 0.3)) { selection = option.value }
                } label: {
                    Text(verbatim: option.label)
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 22)
                        .foregroundStyle(selection == option.value ? Theme.ink : Theme.secondary)
                        .background {
                            if selection == option.value {
                                Capsule().fill(Theme.chipFill).matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.tileFill))
    }
}

// MARK: General

private struct GeneralTab: View {
    @Bindable var prefs: Preferences
    let rescan: () -> Void
    let shown: Bool
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var confirmRescan = false

    private static let dataNote =
        L("Logs are read on this Mac only. The price list and exchange rates are the only downloads, and both can be turned off.")

    var body: some View {
        SettingsCard(icon: "menubar.rectangle", title: L("Menu bar and panel")) {
            SettingsRow(label: L("Menu bar text")) {
                Picker(L("Menu bar text"), selection: $prefs.menuText) {
                    Text(L("None")).tag(MenuText.none)
                    Text(L("Today's cost")).tag(MenuText.todayCost)
                    Text(L("This week's cost")).tag(MenuText.weekCost)
                    Text(L("Today's tokens")).tag(MenuText.todayTokens)
                }
                .fixedSize()
            }
            SettingsRow(label: L("Panel opens on")) {
                Picker(L("Panel opens on"), selection: $prefs.defaultPeriod) {
                    ForEach(Snapshot.periodIDs, id: \.self) { Text(periodName($0)).tag($0) }
                }
                .fixedSize()
            }
            SettingsRow(label: L("Language"), detail: L("Takes effect after restarting the app.")) {
                PillPicker(selection: $prefs.language, options: [(.system, L("System")), (.en, "English"), (.tr, "Türkçe")])
            }
            SettingsRow(label: L("Launch at login"), last: true) {
                Toggle(L("Launch at login"), isOn: $launchAtLogin)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            }
        }
        .reveal(1, shown: shown)
        SettingsCard(icon: "externaldrive.fill", title: L("Data"), footer: Self.dataNote) {
            SettingsRow(label: L("Update prices daily from models.dev")) {
                Toggle(L("Update prices daily from models.dev"), isOn: $prefs.refreshPrices)
                    .toggleStyle(.switch).controlSize(.small)
            }
            SettingsRow(label: L("Usage ledger"), last: true) {
                Button(L("Rescan all logs…")) { confirmRescan = true }
                    .controlSize(.small)
            }
        }
        .reveal(2, shown: shown)
        .confirmationDialog(L("Rescan all logs?"), isPresented: $confirmRescan) {
            Button(L("Rescan"), role: .destructive, action: rescan)
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("The ledger is rebuilt from the logs on disk. Days whose logs were deleted are lost."))
        }
        UpdatesCard(shown: shown)
    }
}

// MARK: Panel

private struct PanelTab: View {
    @Bindable var prefs: Preferences
    let shown: Bool

    // swiftlint:disable:next line_length
    private static let quotaNote = L("Limits are not in the logs, so this is the one part that goes online. It reads the sign-in Claude Code (Keychain) and Codex (auth.json) saved, without changing or keeping it, and sends it only to their own usage endpoints, api.anthropic.com and chatgpt.com. Antigravity is asked through its CLI (agy /usage). macOS may ask once to allow reading the Claude item.")

    var body: some View {
        SettingsCard(icon: "rectangle.stack.fill", title: L("Extra sections"),
                     footer: L("All off by default, to keep the panel simple. Everything comes from the logs on this Mac.")) {
            toggle(L("Tool details"), L("Click a tool to see its tokens, sessions, top model and 30 days."), $prefs.showProviderDetails)
            toggle(L("Projects"), L("The most expensive project folders of the period."), $prefs.showProjects)
            toggle(L("Last 30 days"), L("Adds a rolling 30-day period to the picker."), $prefs.showLast30)
            toggle(L("Log coverage"), L("How many log files each tool has here."), $prefs.showCoverage, last: true)
        }
        .reveal(1, shown: shown)
        SettingsCard(icon: "gauge.with.dots.needle.67percent", title: L("Limits"), footer: Self.quotaNote) {
            toggle(L("Show subscription limits"), L("Session, week and month windows, every 15 minutes."), $prefs.showQuotas, last: true)
        }
        .reveal(2, shown: shown)
        SettingsCard(icon: "keyboard", title: L("Shortcut")) {
            toggle(L("Open the panel with ⌥⌘U"), nil, $prefs.panelHotkey, last: true)
        }
        .reveal(3, shown: shown)
    }

    private func toggle(_ label: String, _ detail: String?, _ value: Binding<Bool>, last: Bool = false) -> some View {
        SettingsRow(label: label, detail: detail, last: last) {
            Toggle(label, isOn: value).toggleStyle(.switch).controlSize(.small)
        }
    }
}

// MARK: Providers

private struct ProvidersTab: View {
    @Bindable var prefs: Preferences
    let store: UsageStore
    let shown: Bool

    var body: some View {
        SettingsCard(icon: "square.stack.3d.up.fill", title: L("Tools"),
                     footer: L("Only token counts and timestamps are read, never prompts or replies.")) {
            ForEach(Theme.providerIDs, id: \.self) { id in
                SettingsRow(label: Theme.providerName(id), detail: status(id), last: id == Theme.providerIDs.last) {
                    Toggle(Theme.providerName(id), isOn: Binding(
                        get: { !prefs.disabledProviders.contains(id) },
                        set: { on in
                            if on { prefs.disabledProviders.remove(id) } else { prefs.disabledProviders.insert(id) }
                        }))
                        .toggleStyle(.switch).controlSize(.small)
                }
                .overlay(alignment: .leading) {
                    Circle().fill(Theme.providerColor(id)).frame(width: 7, height: 7).offset(x: -14)
                }
                .padding(.leading, 14)
            }
        }
        .reveal(1, shown: shown)
    }

    private func status(_ id: String) -> String {
        if let problem = store.problems[id] { return problem }
        switch store.snapshot?.coverage.sources[id] {
        case "ok": return L("Found")
        case "partial": return L("Found, some records skipped")
        case "missing": return L("Not installed")
        case "disabled": return L("Off")
        case let other?: return other
        case nil: return ""
        }
    }
}
