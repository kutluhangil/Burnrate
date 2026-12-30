import AppKit
import LiteUI
import MacVitals
import Observation
import SwiftUI
import UsageCore

/// Burnrate Lite: the sandboxed App Store edition. It lives in the menu bar and reads only the
/// folders the user opened to it.
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let prefs = LitePreferences()
    private let folders = FolderAccess()
    private let store = LiteStore(defaults: .standard)
    private let keepAwake = KeepAwake()
    private var core: CoreClient?
    private var item: StatusItem?
    private var window: NSWindow?
    /// What the running core was started with; nil before the first start.
    private var running: Source?

    private struct Source: Equatable {
        var sample: Bool
        var environment: [String: String]
        var flags: [String]
    }

    /// `NSApplication` holds its delegate weakly.
    private static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_: Notification) {
        let actions = LiteActions(openSettings: { [weak self] in self?.openSettings() },
                                  readClaudeLimits: { [weak self] in self?.readClaudeLimits() },
                                  savePicture: { [weak self] in self?.savePicture($0, name: $1) },
                                  quit: { NSApp.terminate(nil) })
        item = StatusItem(store: store, prefs: prefs, folders: folders, keepAwake: keepAwake, actions: actions)
        if let binary = Bundle.main.url(forAuxiliaryExecutable: "burnrate-lite-core") {
            core = CoreClient(executable: binary) { [weak self] event in self?.store.handle(event) }
        }
        follow()
        if !prefs.setupDone { openSettings() }
    }

    func applicationWillTerminate(_: Notification) {
        keepAwake.set(false)
        core?.stop()
    }

    /// Opening the app again while it runs (Finder, Launchpad) shows its window.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        openSettings()
        return false
    }

    /// Starts, restarts or stops the core when the open folders or a setting it depends on change.
    private func follow() {
        withObservationTracking {
            let source = Source(sample: prefs.sampleData, environment: folders.environment,
                                flags: prefs.coreFlags(providers: folders.providers))
            if source != running { start(source) }
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
    }

    private func start(_ source: Source) {
        if running?.sample != source.sample || running?.environment != source.environment { store.reset() }
        running = source
        if source.sample {
            core?.stop()
            store.rehearse(SampleData.events())
        } else if source.environment.isEmpty {
            core?.stop()
        } else {
            core?.environment = source.environment
            core?.start(flags: source.flags)
        }
    }

    /// The panel floats above the system's open panel, so it steps aside while that asks.
    private func readClaudeLimits() {
        item?.closePanel()
        folders.choose(.claudeLimits)
        item?.openPanel()
    }

    /// Writes only where the user says. The panel steps aside for the system's save panel too.
    private func savePicture(_ data: Data, name: String) {
        item?.closePanel()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = name
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func openSettings() {
        item?.closePanel()
        window?.close()
        let welcome = !prefs.setupDone
        let host = NSHostingController(rootView: LiteSettings(prefs: prefs, folders: folders, welcome: welcome) { [weak self] in
            self?.finishSettings(welcome: welcome)
        })
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = welcome ? String(localized: "Welcome to Burnrate Lite") : String(localized: "Burnrate Lite Settings")
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func finishSettings(welcome: Bool) {
        prefs.setupDone = true
        window?.close()
        window = nil
        guard welcome else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.item?.openPanel() }
    }
}
