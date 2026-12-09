import AppKit
import MacMonitor
import SwiftUI
import UsageCore
import UsageUI

/// The dashboard window. While it is open the Mac is sampled every 2 seconds (with processes on the Mac tab) and
/// Docker every 5 seconds; closing it drops back to whatever the panel and menu bar need.
@MainActor
final class DashboardWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let mac: MacMonitor
    private let docker: DockerMonitor

    init(store: UsageStore, prefs: Preferences, mac: MacMonitor, docker: DockerMonitor, keepAwake: KeepAwake,
         actions: DashboardActions) {
        self.mac = mac
        self.docker = docker
        let host = NSHostingController(rootView: DashboardRoot(store: store, prefs: prefs, mac: mac, docker: docker,
                                                               keepAwake: keepAwake, actions: actions))
        window = NSWindow(contentViewController: host)
        super.init()
        window.title = String(localized: "Burnrate Dashboard")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.minSize = DashboardView.minSize
        window.setContentSize(NSSize(width: 1040, height: 760))
        window.delegate = self
        if !window.setFrameUsingName("BurnrateDashboard") { window.center() }
        window.setFrameAutosaveName("BurnrateDashboard")
    }

    func show() {
        mac.want(.dashboard, true)
        docker.want(.dashboard, true)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_: Notification) {
        mac.want(.dashboard, false)
        docker.want(.dashboard, false)
    }
}

/// Holds the selected tab for the window's lifetime.
private struct DashboardRoot: View {
    let store: UsageStore
    let prefs: Preferences
    let mac: MacMonitor
    let docker: DockerMonitor
    let keepAwake: KeepAwake
    let actions: DashboardActions
    @State private var tab = DashboardView.Tab.overview

    var body: some View {
        DashboardView(store: store, prefs: prefs, mac: mac, docker: docker, keepAwake: keepAwake, actions: actions, tab: $tab)
            .ignoresSafeArea()
    }
}
