import ServiceManagement
import SwiftUI
import UsageCore

/// The window shown on first launch: what Burnrate does, which tools it found, limits, and a few
/// preferences. Four steps on the sand; `finish` runs from the last one.
public struct WelcomeView: View {
    @Bindable var prefs: Preferences
    let store: UsageStore
    let finish: () -> Void
    @State private var step: Int
    @State private var forward = true

    public init(prefs: Preferences, store: UsageStore, finish: @escaping () -> Void) {
        self.init(prefs: prefs, store: store, step: 0, finish: finish)
    }

    init(prefs: Preferences, store: UsageStore, step: Int, finish: @escaping () -> Void) {
        self.prefs = prefs
        self.store = store
        self.finish = finish
        _step = State(initialValue: step)
    }

    static let stepCount = 4

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeader(step: $step, count: Self.stepCount)
            Group {
                switch step {
                case 0: IntroStep()
                case 1: ToolsStep(snapshot: store.snapshot)
                case 2: LimitsStep(prefs: prefs, hook: store.claudeHook)
                default: PreferencesStep(prefs: prefs, fx: store.snapshot?.fx)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .id(step)
            .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .opacity))
            HStack {
                Button(L("Back")) { go(step - 1) }
                    .buttonStyle(WelcomeButton(primary: false))
                    .opacity(step == 0 ? 0 : 1)
                    .disabled(step == 0)
                Spacer()
                Button(step == Self.stepCount - 1 ? L("Open Burnrate") : L("Continue")) {
                    if step == Self.stepCount - 1 { finish() } else { go(step + 1) }
                }
                .buttonStyle(WelcomeButton(primary: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .frame(width: 620, height: 460)
        .foregroundStyle(Dot.sandInk)
        .background { SandBackground().ignoresSafeArea() }
        .clipped()
    }

    private func go(_ target: Int) {
        forward = target > step
        withAnimation(.spring(duration: 0.45, bounce: 0.15)) { step = min(Self.stepCount - 1, max(0, target)) }
    }
}

// MARK: Frame

private struct StepHeader: View {
    @Binding var step: Int
    let count: Int

    var body: some View {
        HStack {
            Text(L("Step \(step + 1) of \(count)")).font(.system(size: 13)).foregroundStyle(Dot.sandInk2)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(Dot.sandInk)
                        .frame(width: i == step ? 22 : 6, height: 6)
                        .opacity(i <= step ? 0.85 : 0.2)
                }
            }
            .animation(.spring(duration: 0.4), value: step)
            .accessibilityHidden(true)
        }
    }
}

private struct WelcomeButton: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 16)
            .frame(height: 30)
            .foregroundStyle(primary ? Dot.ink : Dot.sandInk2)
            .background { if primary { Capsule().fill(Dot.glass) } }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// A step's title and the line under it.
private struct StepTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 24)).tracking(-0.67)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(Dot.sandInk2)
        }
    }
}

/// A glass row: the tools' dots, a title with a line under it, and something on the right.
private struct GlassLine<Trailing: View>: View {
    var dots: [Color] = []
    let title: String
    let detail: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 11) {
            if !dots.isEmpty {
                HStack(spacing: -3) {
                    ForEach(dots.indices, id: \.self) { i in
                        Circle().fill(dots[i]).frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Dot.glass, lineWidth: dots.count > 1 ? 1.5 : 0))
                    }
                }
                .frame(width: 18, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.system(size: 13.5))
                Text(verbatim: detail).font(Dot.small).foregroundStyle(Dot.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .foregroundStyle(Dot.ink)
        .padding(.horizontal, Dot.padding)
        .padding(.vertical, 12)
        .dotTile()
    }
}

// MARK: Steps

private struct IntroStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 0)
            HStack(spacing: 22) {
                Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                    .resizable()
                    .frame(width: 92, height: 92)
                    .frame(width: 120, height: 120)
                    .dotTile(radius: 26)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Welcome to Burnrate")).font(.system(size: 30)).tracking(-0.84)
                    Text(L("Cost, limits and your Mac, read from the logs your AI tools already write. Nothing leaves this Mac."))
                        .font(.system(size: 14)).foregroundStyle(Dot.sandInk2)
                        .lineSpacing(3)
                        .frame(maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Dot.gap) {
                sample("$12.40", L("what you spend"))
                sample("64%", L("how close to limits"))
                sample("48°", L("how your Mac is doing"))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
    }

    private func sample(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            DotMatrixText(text: value, dot: 3)
            Text(caption).font(Dot.small).foregroundStyle(Dot.ink2)
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
    }
}

private struct ToolsStep: View {
    let snapshot: Snapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 0)
            StepTitle(title: L("Found on this Mac"), subtitle: L("Burnrate reads these logs. It never reads prompts or replies."))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Dot.gap), GridItem(.flexible())], spacing: Dot.gap) {
                ForEach(Theme.providerIDs, id: \.self) { id in
                    let found = Self.found(snapshot, id)
                    GlassLine(dots: [found ? Theme.providerColor(id) : Dot.ink2], title: Theme.providerName(id), detail: detail(id)) {
                        Text(verbatim: found ? "✓" : "—").font(Dot.small).foregroundStyle(Dot.ink2)
                    }
                    .opacity(found || snapshot == nil ? 1 : 0.6)
                }
            }
            Spacer(minLength: 0)
        }
    }

    static func found(_ snapshot: Snapshot?, _ id: String) -> Bool {
        guard let state = snapshot?.coverage.sources[id] else { return false }
        return state == "ok" || state == "partial"
    }

    private func detail(_ id: String) -> String {
        guard let snapshot else { return L("Looking…") }
        switch snapshot.coverage.sources[id] {
        case "disabled": return L("turned off in Settings")
        case "ok", "partial":
            guard let all = snapshot.periods["all"]?.byProvider.first(where: { $0.id == id }), all.sessions > 0 else {
                return L("logs found")
            }
            return L("\(all.sessions) sessions · \(Format.tokens(all.tokens.total)) tokens")
        default: return L("not installed")
        }
    }
}

private struct LimitsStep: View {
    @Bindable var prefs: Preferences
    let hook: ClaudeHook

    var body: some View {
        VStack(alignment: .leading, spacing: Dot.gap) {
            Spacer(minLength: 0)
            StepTitle(title: L("Limits"), subtitle: L("Measured on this Mac, from what your tools already write."))
                .padding(.bottom, 18 - Dot.gap)
            GlassLine(dots: [Theme.providerColor("claude")], title: L("Claude, from its status line"),
                      detail: ClaudeHookControl.detail(hook)) {
                ClaudeHookControl(hook: hook)
            }
            GlassLine(dots: ["codex", "antigravity", "copilot"].map(Theme.providerColor), title: L("Codex, Antigravity and Copilot"),
                      detail: L("Read from their own logs, automatically. Nothing to set up.")) {
                Text(verbatim: "✓").font(Dot.small).foregroundStyle(Dot.ink2)
            }
            GlassLine(title: L("Live quota over the network"),
                      detail: L("Asks Anthropic, OpenAI and Google with the sign-in your tools already keep. Off by default.")) {
                Toggle(L("Live quota over the network"), isOn: $prefs.showQuotas)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Dot.teal)
            }
            Spacer(minLength: 0)
        }
        .task { hook.refresh() }
    }
}

private struct PreferencesStep: View {
    @Bindable var prefs: Preferences
    let fx: Snapshot.ExchangeRates?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 0)
            StepTitle(title: L("Preferences"), subtitle: L("You can change these in Settings later."))
            VStack(spacing: 0) {
                SettingsRow(label: L("Daily budget")) {
                    AmountField(usd: $prefs.dailyBudget, display: prefs.display(fx: fx))
                }
                SettingsRow(label: L("Currency")) {
                    PillPicker(selection: $prefs.currency, options: CurrencyDisplay.codes.map { ($0, $0) })
                }
                SettingsRow(label: L("Language"), detail: L("Takes effect after restarting the app.")) {
                    PillPicker(selection: $prefs.language, options: [(.system, L("System")), (.en, "English"), (.tr, "Türkçe")])
                }
                SettingsRow(label: L("Open at login"), last: true) {
                    Toggle(L("Open at login"), isOn: $launchAtLogin)
                        .toggleStyle(.switch).controlSize(.small).tint(Dot.teal)
                        .onChange(of: launchAtLogin) { _, on in
                            do {
                                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            } catch {
                                launchAtLogin = SMAppService.mainApp.status == .enabled
                            }
                        }
                }
            }
            .foregroundStyle(Dot.ink)
            .padding(.horizontal, Dot.padding)
            .padding(.vertical, 6)
            .dotTile()
            Spacer(minLength: 0)
        }
    }
}
