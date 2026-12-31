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
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let prefs = LitePreferences()
    private let folders = FolderAccess()
    private let store = LiteStore(defaults: .standard)
    private let keepAwake = KeepAwake()
    private var core: CoreClient?
    private var item: StatusItem?
    private var notifier: LimitNotifier?
    private var feed: WidgetFeed?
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
                                  openTour: { [weak self] in self?.openTour() },
                                  openHonours: { [weak self] in self?.openHonours() },
                                  openWeek: { [weak self] in self?.openWeek() },
                                  readClaudeLimits: { [weak self] in self?.readClaudeLimits() },
                                  savePicture: { [weak self] in self?.savePicture($0, name: $1) },
                                  quit: { NSApp.terminate(nil) })
        NSApp.mainMenu = MainMenu.make(target: self, settings: #selector(openSettings), about: #selector(openAbout))
        item = StatusItem(store: store, prefs: prefs, folders: folders, keepAwake: keepAwake, actions: actions)
        if let binary = Bundle.main.url(forAuxiliaryExecutable: "burnrate-lite-core") {
            core = CoreClient(executable: binary) { [weak self] event in self?.store.handle(event) }
        }
        notifier = LimitNotifier(store: store, prefs: prefs) { [weak self] in self?.item?.openPanel() }
        feed = WidgetFeed(store: store, prefs: prefs)
        NotificationCenter.default.addObserver(self, selector: #selector(timeZoneChanged), name: .NSSystemTimeZoneDidChange, object: nil)
        follow()
        if !prefs.setupDone { openTour() }
    }

    func applicationWillTerminate(_: Notification) {
        keepAwake.set(false)
        core?.stop()
    }

    /// Opening the app again while it runs (Finder, Launchpad) shows its window.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        if prefs.setupDone { openSettings() } else { openTour() }
        return false
    }

    /// A click on the widget.
    func application(_: NSApplication, open _: [URL]) {
        if prefs.setupDone { item?.openPanel() } else { openTour() }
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

    /// The core files usage under local days and reads the time zone once, when it starts.
    @objc private func timeZoneChanged() {
        if let running, !running.sample { start(running) }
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

    @objc private func openAbout() { AboutPanel.show() }

    @objc private func openSettings() {
        show(LiteSettings(prefs: prefs, folders: folders) { [weak self] in self?.closeWindow() },
             title: String(localized: "Burnrate Lite Settings"))
    }

    private func openHonours() {
        show(HonoursView(store: store, prefs: prefs), title: String(localized: "Levels and badges"))
    }

    private func openWeek() {
        show(WeekView(store: store, prefs: prefs) { [weak self] in self?.savePicture($0, name: $1) },
             title: String(localized: "Week's card"))
    }

    /// The first run's steps; the last one ends at the open panel.
    private func openTour() {
        show(LiteTour(prefs: prefs, folders: folders) { [weak self] in
            self?.prefs.setupDone = true
            self?.closeWindow()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.item?.openPanel() }
        }, title: String(localized: "Welcome to Burnrate Lite"))
    }

    private func show(_ view: some View, title: String) {
        item?.closePanel()
        window?.close()
        // The window opens on the screen in use; its title bar takes no room of its own.
        let room = (NSScreen.main?.visibleFrame.height ?? 800) - 16
        let host = NSHostingController(rootView: FittedPage(maxHeight: room, page: view))
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func closeWindow() { window?.close() }

    /// A closed window goes with its content, which would otherwise keep moving unseen.
    func windowWillClose(_ note: Notification) {
        guard let closed = note.object as? NSWindow, closed === window else { return }
        window = nil
        // After the click or key that closed it has run its course.
        DispatchQueue.main.async { closed.contentViewController = nil }
    }
}
