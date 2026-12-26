import AppKit
import Foundation
import MacMonitor
import SwiftUI
import Testing
@testable import UsageCore
@testable import UsageUI

/// The pictures on the website and in the README, from the real views with the example data the
/// snapshot tests use. Runs only when BURNRATE_MEDIA_DIR is set; BURNRATE_MEDIA_LANG=tr renders Turkish:
/// `BURNRATE_MEDIA_DIR=/tmp/media BURNRATE_MEDIA_LANG=tr swift test --filter MediaRenders`
@MainActor
struct MediaRenders {
    @Test func rendersMedia() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_MEDIA_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        localizationOverride = lang == "en" ? nil : languageBundle(lang)
        defer { localizationOverride = nil }
        _ = NSApplication.shared
        let shots = PanelSnapshotTests()
        let out = URL(fileURLWithPath: dir)
        let name = UserDefaults.testSuiteName("burnrate-media")
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removeTestSuite(name) }
        let prefs = Preferences(defaults: defaults)
        prefs.showQuotas = true

        let store = UsageStore()
        store.handle(.snapshot(try PanelSnapshotTests.snapshotWithLiveLimits()))
        store.handle(.activity(PanelSnapshotTests.workingSessions))
        let mac = MacMonitor(preview: try PanelSnapshotTests.macSnapshot(), cpuHistory: PanelSnapshotTests.cpuHistory,
                             gpuHistory: PanelSnapshotTests.gpuHistory)
        let keepAwake = KeepAwake()
        keepAwake.set(true)
        defer { keepAwake.set(false) }
        func panel(_ page: String?, height: CGFloat = .infinity) -> some View {
            PanelRoot(panel: PanelView(store: store, prefs: prefs, actions: PanelActions(openSettings: {}, quit: {}),
                                       mac: mac, keepAwake: keepAwake, page: page), maxHeight: height)
        }

        // Website hero: the menu bar item above the panel, on a transparent background.
        let total = store.snapshot?.periods["today"]?.cost ?? 0
        let hero = VStack(spacing: 14) {
            MenuPill(text: "~" + Format.money(total, in: prefs.display(fx: store.snapshot?.fx)))
            panel("overview", height: 600)
        }
        .padding(28)
        .environment(\.locale, Locale(identifier: lang))
        try await shots.render(hero, to: out.appendingPathComponent("hero-panel-\(lang).png"), background: nil)

        try await shots.render(panel("overview", height: 980).padding(20),
                               to: out.appendingPathComponent("panel-\(lang).png"), background: nil)
        try await shots.render(panel(nil).padding(20), to: out.appendingPathComponent("panel-claude-\(lang).png"), background: nil)
        try await shots.render(SettingsView(prefs: prefs, store: store, rescan: {}, tab: .layout),
                               to: out.appendingPathComponent("settings-layout-\(lang).png"), background: nil)
    }
}

/// The menu bar item as the hero shows it: the app icon, a green "working" light and today's cost.
private struct MenuPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            if let icon = NSImage(contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().appendingPathComponent("../../../../../site/public/favicon.png").standardizedFileURL) {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Circle().fill(Color(red: 0.36, green: 0.85, blue: 0.48)).frame(width: 6, height: 6)
            Text(verbatim: text).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .background(Color.black.opacity(0.82), in: .capsule)
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }
}
