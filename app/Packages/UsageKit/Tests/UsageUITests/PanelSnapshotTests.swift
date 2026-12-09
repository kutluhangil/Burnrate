import AppKit
import Foundation
import MacMonitor
import SwiftUI
import Testing
@testable import UsageCore
@testable import UsageUI

/// Renders the real panel off screen, lets its opening animations finish and saves a PNG, so the
/// design can be checked without clicking the menu bar. Runs only when BURNRATE_SNAPSHOT_DIR is set:
/// `BURNRATE_SNAPSHOT_DIR=/tmp/shots swift test --filter PanelSnapshotTests`
@MainActor
struct PanelSnapshotTests {
    static let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("../../../../../core/testdata/snapshot-v1.json")
        .standardizedFileURL

    @Test func rendersPanel() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let snapshot = try Self.snapshotWithRecentDays()
        let name = "burnrate-snapshot-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = Preferences(defaults: defaults)
        prefs.dailyBudget = 60

        prefs.showQuotas = true
        for (file, sessions) in [("panel-idle", Self.idleSessions), ("panel-working", Self.workingSessions)] {
            let store = UsageStore()
            store.handle(.snapshot(snapshot))
            store.handle(.activity(sessions))
            if let quota = Self.quota() { store.handle(quota) }
            let root = PanelRoot(panel: PanelView(store: store, prefs: prefs,
                                                  actions: PanelActions(openSettings: {}, quit: {})))
            try await render(root, to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
        }
        // The Month card with a budget the forecast runs past.
        prefs.defaultPeriod = "month"
        prefs.monthlyBudget = 2000
        let monthStore = UsageStore()
        monthStore.handle(.snapshot(snapshot))
        try await render(PanelRoot(panel: PanelView(store: monthStore, prefs: prefs,
                                                    actions: PanelActions(openSettings: {}, quit: {}))),
                         to: URL(fileURLWithPath: dir).appendingPathComponent("panel-month.png"))
        let store = UsageStore(claudeHook: ClaudeHook(status: StatusLineStatus(installed: false, otherCommand: true)))
        store.handle(.snapshot(snapshot))
        if let today = snapshot.periods["today"] {
            try await render(ShareCard(periodTitle: "Today", period: today, currency: .usd),
                             to: URL(fileURLWithPath: dir).appendingPathComponent("share-card.png"))
        }
        try await render(SettingsView(prefs: prefs, store: store, rescan: {}),
                         to: URL(fileURLWithPath: dir).appendingPathComponent("settings.png"))
        prefs.plans = ["claude": "max-5x"]
        try await render(SettingsView(prefs: prefs, store: store, rescan: {}, tab: .panel),
                         to: URL(fileURLWithPath: dir).appendingPathComponent("settings-panel.png"))
        for step in 0..<WelcomeView.stepCount {
            try await render(WelcomeView(prefs: prefs, store: store, step: step, finish: {}),
                             to: URL(fileURLWithPath: dir).appendingPathComponent("welcome-\(step + 1).png"))
        }
        // The limits step once the hook is allowed and has a reading.
        let allowed = UsageStore(claudeHook: ClaudeHook(status: StatusLineStatus(
            installed: true, chained: true, readingAt: .now.addingTimeInterval(-180))))
        allowed.handle(.snapshot(snapshot))
        try await render(WelcomeView(prefs: prefs, store: allowed, step: 2, finish: {}),
                         to: URL(fileURLWithPath: dir).appendingPathComponent("welcome-3-allowed.png"))
    }

    /// The panel with the Mac section, read from a Mac mini M6 under some load.
    @Test func rendersMacSection() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = "burnrate-snapshot-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UsageStore()
        store.handle(.snapshot(try Self.snapshotWithRecentDays()))
        let panel = PanelView(store: store, prefs: Preferences(defaults: defaults), actions: PanelActions(openSettings: {}, quit: {}),
                              mac: MacMonitor(preview: try Self.macSnapshot(), cpuHistory: Self.cpuHistory,
                                                gpuHistory: Self.gpuHistory))
        try await render(PanelRoot(panel: panel), to: URL(fileURLWithPath: dir).appendingPathComponent("panel-mac.png"))
    }

    @Test func rendersDockerSection() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = "burnrate-snapshot-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = Preferences(defaults: defaults)
        prefs.showMac = false
        let store = UsageStore()
        store.handle(.snapshot(try Self.snapshotWithRecentDays()))
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../../core/testdata/docker-v1.json").standardizedFileURL
        let report = try Snapshot.decoder().decode(DockerReport.self, from: Data(contentsOf: fixture))
        let panel = PanelView(store: store, prefs: prefs, actions: PanelActions(openSettings: {}, quit: {}),
                              docker: DockerMonitor(preview: report))
        try await render(PanelRoot(panel: panel), to: URL(fileURLWithPath: dir).appendingPathComponent("panel-docker.png"))
    }

    static let cpuHistory: [Double] = [12, 18, 9, 22, 40, 64, 71, 55, 38, 25, 19, 30, 47, 52, 33, 25]
    static let gpuHistory: [Double] = [4, 6, 3, 12, 28, 35, 22, 9, 5, 4, 18, 26, 14, 7, 5, 4]

    static func macSnapshot() throws -> MacSnapshot {
        let json = #"""
        {"takenAt":"2026-12-09T21:30:00Z","machine":{"chip":"Apple M6","osVersion":"27.2"},
         "cpu":{"usage":25.1,"load":[2.9,3.8,4.2],"uptime":86400,"clusters":[
           {"name":"Efficiency","usage":34.2,"cores":[30,40,35,31,36,33]},{"name":"Super","usage":40.7,"cores":[45,36]},
           {"name":"Performance","usage":3.8,"cores":[2,5,4,4]}]},
         "memory":{"totalBytes":34359738368,"usedBytes":28345565184,"appBytes":11854151680,"wiredBytes":5002756096,
           "compressedBytes":11488657408,"cachedBytes":3221225472,"swapUsedBytes":0,"swapTotalBytes":0,"pressure":"normal"},
         "volumes":[{"mountPoint":"/","fileSystem":"apfs","startup":true,"totalBytes":1999307276288,"availableBytes":1428076298240}],
         "diskIO":{"readBytesPerSec":1252352,"writeBytesPerSec":7246848},
         "network":{"downBytesPerSec":33792,"upBytesPerSec":7168},"processes":[],
         "thermal":{"cpu":{"average":65.0,"max":72.7},"cpuPerformance":{"average":66,"max":72.7},
           "cpuEfficiency":{"average":61,"max":64},"gpu":{"average":60,"max":62.8},"soc":{"average":58,"max":61},
           "ssd":{"average":54,"max":55.5},"peak":74.1,"state":"nominal"},
         "fans":[{"index":0,"rpm":1001,"minRPM":1000,"maxRPM":4900,"percent":20.4}],
         "power":{"systemWatts":38.7,"gpuWatts":0.4},"gpuUsage":27,
         "smart":{"failing":false,"criticalWarning":0,"percentUsed":0,"celsius":53.9},
         "health":{"score":83,"grade":"good","penalties":{"cpu":0,"memory":20.4,"disk":0,"thermal":7.7,"io":0}}}
        """#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(MacSnapshot.self, from: Data(json.utf8))
    }

    /// Limits a few hours into a Claude window, a Codex week and an Antigravity group.
    static func quota() -> CoreEvent? {
        let soon = Date.now.addingTimeInterval(3 * 3600 + 720).formatted(.iso8601)
        let week = Date.now.addingTimeInterval(4 * 86400).formatted(.iso8601)
        let line = """
            {"type":"quota","fetched_at":"\(Date.now.formatted(.iso8601))","providers":[\
            {"id":"claude","state":"ok","plan":"max","windows":[\
            {"id":"session","label":"5-hour session","used_percent":64,"resets_at":"\(soon)"},\
            {"id":"weekly","label":"Week","used_percent":31,"resets_at":"\(week)"}]},\
            {"id":"codex","state":"ok","plan":"plus","windows":[\
            {"id":"session","label":"5-hour session","used_percent":18,"resets_at":"\(soon)"}]},\
            {"id":"antigravity","state":"ok","windows":[\
            {"id":"3p-weekly","label":"Claude and GPT, week","used_percent":93,"resets_at":"\(week)"}]}]}
            """
        return CoreEvent.decode(Data(line.utf8))
    }

    /// The shared fixture, with two weeks of made-up days ending today so the chart has bars.
    static func snapshotWithRecentDays() throws -> Snapshot {
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        let costs: [Double] = [12, 18, 9, 31, 44, 27, 8, 0, 22, 57, 39, 61, 48, 42.5]
        let format = Date.ISO8601FormatStyle().year().month().day()
        json["daily"] = costs.enumerated().map { i, cost -> [String: Any] in
            let date = Calendar.current.date(byAdding: .day, value: i - costs.count + 1, to: .now)!
            var providers: [String: Any] = ["claude": ["cost": cost * 0.8, "tokens": Int(cost * 1_400_000), "active_s": 3600]]
            if i % 3 != 1 { providers["codex"] = ["cost": cost * 0.2, "tokens": Int(cost * 300_000), "active_s": 900] }
            return ["date": date.formatted(format), "providers": providers]
        }
        return try Snapshot.decoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: json))
    }

    /// Lets main-actor tasks (delayed animations) and the run loop (display updates) both make progress.
    private func settle(seconds: Double) async throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            try await Task.sleep(for: .milliseconds(16))
            Self.spinRunLoop(0.016)
        }
    }

    private static func spinRunLoop(_ seconds: Double) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    func render(_ view: some View, to url: URL) async throws {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: host.frame.size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = NSColor(red: 0.12, green: 0.12, blue: 0.16, alpha: 1)
        window.contentView = host
        window.orderFrontRegardless()
        try await settle(seconds: 2.5)
        host.frame.size = host.fittingSize
        window.setContentSize(host.frame.size)
        try await settle(seconds: 0.5)
        // Draw the layer tree, which keeps SwiftUI's layer transforms (cacheDisplay drops them).
        let scale: CGFloat = 2
        let size = host.bounds.size
        let ctx = try #require(CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                         bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(window.backgroundColor.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
        ctx.scaleBy(x: scale, y: scale)
        try #require(window.contentView?.superview?.layer ?? host.layer).render(in: ctx)
        let image = try #require(ctx.makeImage())
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: url)
        window.orderOut(nil)
    }

    static let idleSessions = [
        LiveSession(provider: "codex", project: "PriceSpawn", state: "idle",
                    startedAt: .now.addingTimeInterval(-1500), lastEventAt: .now.addingTimeInterval(-240)),
    ]

    static let workingSessions = [
        LiveSession(provider: "claude", project: "Burnrate", state: "working",
                    startedAt: .now.addingTimeInterval(-420), lastEventAt: .now.addingTimeInterval(-2),
                    branch: "main", client: "cli"),
        LiveSession(provider: "claude", project: "Neural-Vault", state: "idle",
                    startedAt: .now.addingTimeInterval(-900), lastEventAt: .now.addingTimeInterval(-60),
                    branch: "feature/ntfy", client: "claude-vscode"),
        LiveSession(provider: "codex", project: "PriceSpawn", state: "idle",
                    startedAt: .now.addingTimeInterval(-1500), lastEventAt: .now.addingTimeInterval(-240)),
    ]
}
