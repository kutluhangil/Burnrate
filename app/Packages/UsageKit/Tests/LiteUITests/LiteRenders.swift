import AppKit
import MacVitals
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// The App Store screenshots (2880 × 1800), drawn from the real panel with the sample data. Runs
/// only when BURNRATE_MEDIA_DIR is set; BURNRATE_MEDIA_LANG=tr renders Turkish:
/// `BURNRATE_MEDIA_DIR=/tmp/lite swift test --filter LiteRenders`
@MainActor
struct LiteRenders {
    private struct Shot {
        let file: String
        let title: [String: String]
        let line: [String: String]
        let hour: Int
        let thisHour: Double
        var tokens = false
        var awake = false
        var period = "today"
        var screen = ScreenTint.color
    }

    private static let shots = [
        Shot(file: "1-stage",
             title: ["en": "Your AI tools,\nhard at work", "tr": "Yapay zekâ araçların\niş başında"],
             line: ["en": "Each tool has its own pixel character. When it works, the character works.",
                    "tr": "Her aracın kendi piksel karakteri var. Araç çalışınca o da çalışır."],
             hour: 10, thisHour: 1.2),
        Shot(file: "2-limits",
             title: ["en": "Limits, spend\nand time", "tr": "Limit, harcama\nve süre"],
             line: ["en": "Today, this week or everything in the logs, in dollars, euros or lira.",
                    "tr": "Bugün, bu hafta ya da loglardaki her şey; dolar, euro ya da lira."],
             hour: 15, thisHour: 7.1, period: "week"),
        Shot(file: "3-phosphor",
             title: ["en": "Pick your\nphosphor", "tr": "Fosforunu\nseç"],
             line: ["en": "Colour, amber, green or ice. Click the cup and the Mac stays awake while agents work.",
                    "tr": "Renkli, kehribar, yeşil ya da buz. Fincana tıkla, araçlar çalışırken Mac uyumasın."],
             hour: 22, thisHour: 0, tokens: true, awake: true, screen: .green),
    ]

    @Test func rendersScreenshots() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_MEDIA_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        if lang != "en" { localizationOverride = Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) }
        defer { localizationOverride = nil }
        _ = NSApplication.shared
        let name = "burnrate-lite-media"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let folders = FolderAccess(defaults: defaults)
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        for shot in Self.shots {
            let prefs = LitePreferences(defaults: defaults)
            prefs.sampleData = true
            prefs.measure = shot.tokens ? .tokens : .cost
            prefs.period = shot.period
            prefs.screen = shot.screen
            let awake = KeepAwake()
            awake.set(shot.awake)
            defer { awake.set(false) }
            let clock = try #require(Calendar.current.date(bySettingHour: shot.hour, minute: 41, second: 0, of: .now))
            let store = LiteStore()
            SampleData.events(at: clock, thisHour: shot.thisHour).forEach(store.handle)
            let panel = LitePanel(store: store, prefs: prefs, folders: folders, keepAwake: awake,
                                  actions: LiteActions(openSettings: {}, quit: {}), clock: clock)
            let page = HStack(spacing: 70) {
                VStack(alignment: .leading, spacing: 22) {
                    Text(shot.title[lang] ?? "").font(.system(size: 58, weight: .bold)).foregroundStyle(.white)
                    Text(shot.line[lang] ?? "").font(.system(size: 23)).foregroundStyle(Color(white: 0.68)).lineSpacing(5)
                }
                .frame(width: 640, alignment: .leading)
                panel.fixedSize().scaleEffect(0.8).frame(width: 330, height: 860)
            }
            .frame(width: 1440, height: 900)
            .background(LinearGradient(colors: [Color(white: 0.1), Color(white: 0.02)], startPoint: .top, endPoint: .bottom))
            .environment(\.locale, Locale(identifier: lang == "tr" ? "tr_TR" : "en_US"))
            let renderer = ImageRenderer(content: page)
            renderer.scale = 2
            renderer.isOpaque = true
            let image = try #require(renderer.cgImage)
            let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try data.write(to: URL(fileURLWithPath: dir).appending(path: "\(lang)-\(shot.file).png"))
        }
    }

    /// Every character at work, together and asleep: `BURNRATE_STAGE_SHEET=/tmp/stage.png`.
    @Test func rendersStageSheet() throws {
        guard let path = ProcessInfo.processInfo.environment["BURNRATE_STAGE_SHEET"] else { return }
        let casts = LiteTools.providers.map { [$0] } + [["claude", "codex"], ["claude", "codex", "antigravity"]]
        func cell(_ stage: Stage) -> some View {
            Canvas { context, _ in
                for y in 0..<Stage.rows {
                    for x in 0..<Stage.cols {
                        let color = stage[x, y].map(Color.init(rgb:)) ?? Ink.unlit
                        context.fill(Path(CGRect(x: x * 6, y: y * 6, width: 5, height: 5)), with: .color(color))
                    }
                }
            }
            .frame(width: CGFloat(Stage.cols) * 6, height: CGFloat(Stage.rows) * 6).background(Ink.well)
        }
        func menu(_ provider: String, _ step: Int?) -> some View {
            let text = step == 1 ? "$120.73 · Brewing…" : nil
            return Image(nsImage: MenuPicture(provider: provider, working: step != nil, step: step ?? 0, text: text).image())
        }
        let sheet = VStack(spacing: 8) {
            ForEach(casts, id: \.self) { cast in
                HStack(spacing: 8) { ForEach([2, 5, 9, 14], id: \.self) { cell(Stage(cast: cast, resting: "claude", tick: $0)) } }
            }
            HStack(spacing: 8) {
                ForEach(LiteTools.providers.dropLast(), id: \.self) { cell(Stage(cast: [], resting: $0, tick: 5)) }
            }
            ForEach([Color(white: 0.15), Color(white: 0.92)], id: \.self) { bar in
                HStack(spacing: 14) { ForEach(LiteTools.providers, id: \.self) { id in menu(id, 1); menu(id, 2); menu(id, nil) } }
                    .padding(6).background(bar)
            }
        }
        .padding(12).background(.black)
        let renderer = ImageRenderer(content: sheet)
        let image = try #require(renderer.cgImage)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
    }

    /// On a short screen the page scrolls and the panel keeps to the height it is given.
    @Test(arguments: [600.0, 760, 2000]) func panelKeepsToItsHeight(_ most: Double) throws {
        let prefs = LitePreferences(defaults: try #require(UserDefaults(suiteName: "LiteRenders.height")))
        prefs.sampleData = true
        let store = LiteStore()
        SampleData.events().forEach(store.handle)
        let panel = LitePanel(store: store, prefs: prefs, folders: FolderAccess(defaults: .standard), keepAwake: KeepAwake(),
                              actions: LiteActions(openSettings: {}, quit: {}), maxHeight: most)
        let height = NSHostingController(rootView: panel).sizeThatFits(in: NSSize(width: 1000, height: 5000)).height
        #expect(height <= most && height > min(most, 900) - 60, "\(height)")
    }
}
