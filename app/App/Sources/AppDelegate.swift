import AppKit
import MacMonitor
import Observation
import SwiftUI
import UsageCore
import UsageUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = Preferences()
    private let store = UsageStore()
    private let mac = MacMonitor()
    private let docker = DockerMonitor()
    private let keepAwake = KeepAwake()
    private var dashboard: DashboardWindow?
    private var systemWatcher: SystemWatcher?
    private var core: CoreClient?
    private var statusItem: StatusItemController?
    private var budget: BudgetWatcher?
    private var limitWatcher: LimitWatcher?
    private var hotKey: HotKey?
    private var coreURL: URL?
    private var settingsWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    private var runningFlags: [String] = []
    private var coreStarted = false

    /// `NSApplication` holds its delegate weakly, so this keeps it.
    private static let delegate = AppDelegate()

    static func main() {
        LegacyDefaults.migrate()
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_: Notification) {
        let actions = PanelActions(openSettings: { [weak self] in self?.openSettings() },
                                   quit: { NSApp.terminate(nil) },
                                   refresh: { [weak self] in self?.refresh() },
                                   export: { [weak self] format in self?.export(format) },
                                   openDashboard: { [weak self] in self?.openDashboard() })
        let item = StatusItemController(store: store, prefs: prefs, actions: actions, mac: mac, docker: docker,
                                        keepAwake: keepAwake)
        statusItem = item
        budget = BudgetWatcher(store: store, prefs: prefs)
        limitWatcher = LimitWatcher(store: store, prefs: prefs)
        systemWatcher = SystemWatcher(prefs: prefs, mac: mac, docker: docker)
        store.onDone = { [weak self] done in self?.turnFinished(done) }

        guard let binary = Bundle.main.url(forAuxiliaryExecutable: "burnrate-core") else {
            store.handle(.problem(CoreProblem(source: "core", message: "burnrate-core is missing from the app bundle")))
            return
        }
        coreURL = binary
        store.claudeHook.core = binary
        docker.core = binary
        followHotKey()
        let client = CoreClient(executable: binary) { [weak self] event in self?.store.handle(event) }
        core = client
        followFlags()

        if CommandLine.arguments.contains("--show-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { item.openPanel() }
        } else if CommandLine.arguments.contains("--show-dashboard") {
            openDashboard()
        } else if CommandLine.arguments.contains("--show-settings") {
            openSettings()
        } else if !prefs.welcomeDone || CommandLine.arguments.contains("--show-welcome") {
            openWelcome()
        }
    }

    func applicationWillTerminate(_: Notification) {
        keepAwake.set(false)
        core?.stop()
    }

    /// Restarts the core whenever a setting that changes its flags changes.
    private func followFlags() {
        withObservationTracking {
            let flags = prefs.coreFlags
            if !coreStarted || flags != runningFlags {
                coreStarted = true
                runningFlags = flags
                core?.start(flags: flags)
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.followFlags() }
        }
    }

    /// Registers ⌥⌘U while the setting is on.
    private func followHotKey() {
        withObservationTracking {
            if prefs.panelHotkey, hotKey == nil {
                hotKey = HotKey { [weak self] in self?.statusItem?.togglePanel() }
            } else if !prefs.panelHotkey, let key = hotKey {
                key.unregister()
                hotKey = nil
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.followHotKey() }
        }
    }

    /// Restarts the core: it rereads what changed and reloads prices and rates.
    private func refresh() {
        core?.start(flags: prefs.coreFlags)
    }

    private func export(_ format: String) {
        statusItem?.closePanel()
        Exporter.save(format: format, snapshot: store.snapshot, core: coreURL, disabled: prefs.disabledProviders)
    }

    private func openDashboard() {
        statusItem?.closePanel()
        if dashboard == nil {
            dashboard = DashboardWindow(store: store, prefs: prefs, mac: mac, docker: docker, keepAwake: keepAwake,
                                        actions: DashboardActions(export: { [weak self] format in self?.export(format) },
                                                                  openSettings: { [weak self] in self?.openSettings() }))
        }
        dashboard?.show()
    }

    private func rescan() {
        core?.start(flags: prefs.coreFlags, oneShot: ["--rescan"])
    }

    private func turnFinished(_ done: TurnDone) {
        statusItem?.hop()
        let play = switch prefs.sound {
        case .off: false
        case .everyTurn: true
        case .longTurns: done.durationS >= 120
        }
        if play { NSSound(named: "Glass")?.play() }
    }

    private func openSettings() {
        statusItem?.closePanel()
        if settingsWindow == nil {
            settingsWindow = Self.sandWindow(SettingsView(prefs: prefs, store: store) { [weak self] in self?.rescan() },
                                             title: String(localized: "Burnrate Settings"))
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// The first-run welcome; finishing it opens the panel so the menu bar item is easy to find.
    private func openWelcome() {
        if welcomeWindow == nil {
            welcomeWindow = Self.sandWindow(WelcomeView(prefs: prefs, store: store) { [weak self] in self?.finishWelcome() },
                                            title: String(localized: "Welcome to Burnrate"))
        }
        NSApp.activate()
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }

    private func finishWelcome() {
        prefs.welcomeDone = true
        welcomeWindow?.close()
        welcomeWindow = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.statusItem?.openPanel() }
    }

    /// A window whose SwiftUI content draws its own sand ground under a hidden title bar.
    private static func sandWindow(_ view: some View, title: String) -> NSWindow {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
