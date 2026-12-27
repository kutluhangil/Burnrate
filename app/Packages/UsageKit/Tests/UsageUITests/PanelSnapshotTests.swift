import AppKit
import Foundation
import MacMonitor
import SwiftUI
import Testing
@testable import UsageCore
import UsageTools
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
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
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

    /// Each tool's page, with limits read moments ago.
    @Test func rendersProviderPages() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
        let prefs = Preferences(defaults: defaults)
        let store = UsageStore()
        store.handle(.snapshot(try Self.snapshotWithLiveLimits()))
        store.handle(.activity(Self.workingSessions))
        for page in [nil, "codex", "antigravity"] as [String?] {
            let panel = PanelView(store: store, prefs: prefs, actions: PanelActions(openSettings: {}, quit: {}), page: page)
            try await render(PanelRoot(panel: panel),
                             to: URL(fileURLWithPath: dir).appendingPathComponent("panel-\(page ?? "claude").png"))
        }
    }

    /// The fixture with limits read just now: Claude's session heading to run out, its week in
    /// reserve, Codex's two windows and an Antigravity model that ran out.
    static func snapshotWithLiveLimits() throws -> Snapshot {
        var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
        let now = Date.now
        func t(_ s: TimeInterval) -> String { now.addingTimeInterval(s).ISO8601Format() }
        func spend(_ end: TimeInterval, _ length: TimeInterval, _ costs: [Double]) -> [[String: Any]] {
            costs.enumerated().map { i, c in
                ["start": t(end - length * Double(i + 1)), "end": t(end - length * Double(i)), "cost": c,
                 "tokens": Int(c * 2_250_000), "unpriced_tokens": 0]
            }
        }
        let hour: TimeInterval = 3600, week = 7 * 24 * hour
        json["limits"] = [
            ["id": "claude", "source": "statusline", "observed_at": t(-120), "windows": [
                ["id": "session", "label": "5 hours", "minutes": 300, "used_percent": 62, "resets_at": t(2 * hour),
                 "confidence": "measured",
                 "pace": ["projected_percent": 131, "risk": "over", "exhausts_at": t(hour + 1200)],
                 "spend": spend(2 * hour, 5 * hour, [14.2, 9.8, 0, 21.4])],
                ["id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 41, "resets_at": t(4 * 24 * hour + 5 * hour),
                 "confidence": "measured",
                 "pace": ["projected_percent": 78, "risk": "healthy", "exhausts_at": NSNull()],
                 "spend": spend(4 * 24 * hour + 5 * hour, week, [182.57, 298.94, 273.56, 300.67])],
            ]],
            ["id": "codex", "source": "logs", "plan": "plus", "observed_at": t(-1500), "windows": [
                ["id": "session", "label": "5 hours", "minutes": 300, "used_percent": 18, "resets_at": t(3 * hour),
                 "confidence": "measured", "spend": spend(3 * hour, 5 * hour, [3.1, 6.4])],
                ["id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 68, "resets_at": t(2 * 24 * hour),
                 "confidence": "measured",
                 "pace": ["projected_percent": 96, "risk": "at_risk", "exhausts_at": NSNull()],
                 "spend": spend(2 * 24 * hour, week, [41.2, 58.9, 12.4])],
            ]],
            ["id": "antigravity", "source": "logs", "observed_at": t(-600), "windows": [
                ["id": "model:gemini-3.8-pro-high", "label": "gemini-3.8-pro-high", "used_percent": 100,
                 "resets_at": t(hour + 900), "confidence": "measured"],
            ]],
        ]
        let format = Date.ISO8601FormatStyle().year().month().day()
        json["daily"] = (0..<30).map { i -> [String: Any] in
            let date = Calendar.current.date(byAdding: .day, value: i - 29, to: now)!
            let wave = abs(sin(Double(i) * 0.7)) * 40 + Double(i % 5) * 6
            var providers: [String: Any] = ["claude": ["cost": wave, "tokens": Int(wave * 2_000_000), "active_s": 3600]]
            if i % 3 != 1 { providers["codex"] = ["cost": wave * 0.3, "tokens": Int(wave * 500_000), "active_s": 900] }
            if i % 4 == 0 { providers["antigravity"] = ["cost": wave * 0.15, "tokens": Int(wave * 300_000), "active_s": 600] }
            return ["date": date.formatted(format), "providers": providers]
        }
        return try Snapshot.decoder().decode(Snapshot.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func rendersDockerSection() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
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

    /// Renders `view` to a PNG at 2x; `background` nil keeps it transparent (site and README media).
    func render(_ view: some View, to url: URL,
                background: NSColor? = NSColor(red: 0.12, green: 0.12, blue: 0.16, alpha: 1)) async throws {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: host.frame.size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = background ?? .clear
        window.isOpaque = background != nil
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

extension PanelSnapshotTests {
    /// The panel with the Mac section (both open and folded), read from a Mac mini M6 under some load.
    @Test func rendersMacSection() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
        let store = UsageStore()
        store.handle(.snapshot(try Self.snapshotWithRecentDays()))
        let mac = MacMonitor(preview: try Self.macSnapshot(), cpuHistory: Self.cpuHistory, gpuHistory: Self.gpuHistory)
        for (file, isOpen) in [("panel-mac", true), ("panel-mac-closed", false)] {
            let prefs = Preferences(defaults: defaults)
            prefs.macOpen = isOpen
            let panel = PanelView(store: store, prefs: prefs, actions: PanelActions(openSettings: {}, quit: {}), mac: mac)
            try await render(PanelRoot(panel: panel), to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
        }
    }

    /// Settings › Layout with Limits moved to the top and Docker added.
    @Test func rendersLayoutSettings() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
        let prefs = Preferences(defaults: defaults)
        prefs.panelOrder = [.limits, .cost] + PanelTile.allCases.filter { $0 != .limits && $0 != .cost }
        prefs.showDocker = true
        try await render(SettingsView(prefs: prefs, store: UsageStore(), rescan: {}, tab: .layout),
                         to: URL(fileURLWithPath: dir).appendingPathComponent("settings-layout.png"))
    }

    /// Everything on at once on a short screen: five live limits three across, the Mac with its four
    /// small boxes in a row, more sessions than fit folded, and the page scrolling under the header.
    @Test func rendersCrowdedPanel() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let name = UserDefaults.testSuiteName("burnrate-snapshot")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removeTestSuite(name) }
        let prefs = Preferences(defaults: defaults)
        let store = UsageStore()
        store.handle(.snapshot(try Self.snapshotWithLiveLimits()))
        let tools = ["claude", "codex", "antigravity"]
        let many: [LiveSession] = (0..<12).map { (i: Int) -> LiveSession in
            let last = Date.now.addingTimeInterval(-60 * Double(i + 1))
            return LiveSession(provider: tools[i % 3], project: "Project-" + String(i + 1), state: i == 0 ? "working" : "idle",
                               startedAt: .now.addingTimeInterval(-3600), lastEventAt: last)
        }
        store.handle(.activity(many))
        let mac = MacMonitor(preview: try Self.macSnapshot(), cpuHistory: Self.cpuHistory, gpuHistory: Self.gpuHistory)
        for (file, height) in [("panel-crowded", CGFloat.infinity), ("panel-crowded-short", 760)] {
            let panel = PanelView(store: store, prefs: prefs, actions: PanelActions(openSettings: {}, quit: {}), mac: mac,
                                  page: "overview")
            try await render(PanelRoot(panel: panel, maxHeight: height), to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
        }
    }
}

extension PanelSnapshotTests {
    /// The header with the Keep Awake cup off and on, beside a short and a long project name.
    @Test func rendersKeepAwake() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let terminal = [TermLine(prompt: "$ ", text: "burnrate"), TermLine(prompt: "› ", text: "today ~$35,88", color: Dot.lime)]
        let off = KeepAwake(), on = KeepAwake()
        on.set(true)
        defer { on.set(false) }
        let view = VStack(spacing: 14) {
            ForEach(["Neural-Vault", "HackerRank-Orchestrate-Dec26"], id: \.self) { project in
                let session = LiveSession(provider: "antigravity", project: project, state: "working",
                                          startedAt: .now, lastEventAt: .now)
                PanelHeader(working: session, terminal: terminal, keepAwake: off)
                PanelHeader(working: session, terminal: terminal, keepAwake: on)
            }
            PanelHeader(working: nil, terminal: terminal, keepAwake: on)
            HStack { KeepAwakeButton(keepAwake: off, showsTitle: true); KeepAwakeButton(keepAwake: on, showsTitle: true) }
        }
        .padding(Theme.padding)
        .frame(width: Theme.panelWidth)
        .sandPanel()
        for lang in ["en", "tr"] {
            localizationOverride = lang == "en" ? nil : languageBundle(lang)
            defer { localizationOverride = nil }
            try await render(view, to: URL(fileURLWithPath: dir).appendingPathComponent("keep-awake-\(lang).png"))
        }
    }
}
