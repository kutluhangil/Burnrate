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
        /// Seconds into the fight.
        var rehearsal = 0.0
    }

    private static let shots = [
        Shot(file: "1-arena",
             title: ["en": "Watch your\ntokens fight", "tr": "Tokenların\ndövüşüyor"],
             line: ["en": "Every blow is real usage. The tool with the most tokens wins the day.",
                    "tr": "Her vuruş gerçek kullanım. En çok token kullanan araç günü kazanır."],
             hour: 10, thisHour: 1.2, rehearsal: 25),
        Shot(file: "2-limits",
             title: ["en": "Limits, spend\nand time", "tr": "Limit, harcama\nve süre"],
             line: ["en": "Today, this week or everything in the logs, in dollars, euros or lira.",
                    "tr": "Bugün, bu hafta ya da loglardaki her şey; dolar, euro ya da lira."],
             hour: 15, thisHour: 7.1, period: "week", rehearsal: 34),
        Shot(file: "3-phosphor",
             title: ["en": "Pick your\nphosphor", "tr": "Fosforunu\nseç"],
             line: ["en": "Colour, amber, green or ice. Click the cup and the Mac stays awake while agents work.",
                    "tr": "Renkli, kehribar, yeşil ya da buz. Fincana tıkla, araçlar çalışırken Mac uyumasın."],
             hour: 22, thisHour: 0, tokens: true, awake: true, screen: .green, rehearsal: 24),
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

        for (day, shot) in Self.shots.enumerated() {
            let prefs = LitePreferences(defaults: defaults)
            prefs.sampleData = true
            prefs.measure = shot.tokens ? .tokens : .cost
            prefs.period = shot.period
            prefs.screen = shot.screen
            let awake = KeepAwake()
            awake.set(shot.awake)
            defer { awake.set(false) }
            // Another day each, so another arena.
            let date = Date.now.addingTimeInterval(Double(day) * 86400)
            let clock = try #require(Calendar.current.date(bySettingHour: shot.hour, minute: 41, second: 0, of: date))
            let store = LiteStore()
            store.rehearse(SampleData.events(at: clock, thisHour: shot.thisHour))
            let panel = LitePanel(store: store, prefs: prefs, folders: folders, keepAwake: awake,
                                  actions: Self.noActions,
                                  clock: clock, rehearsal: shot.rehearsal)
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

    private static func write(_ view: some View, to path: String, scale: CGFloat = 2) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
    }

    /// The fight from second to second, every place and light: `BURNRATE_ARENA_SHEET=/tmp/arena` (a folder).
    @Test func rendersArenaSheet() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_ARENA_SHEET"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func shot(_ fight: Fight, _ place: ArenaPlace) -> some View {
            let image = ArenaPicture(place: place).frame(of: fight).image()
            return image.map { Image(decorative: $0, scale: 1).interpolation(.none).resizable().frame(width: 369, height: 225) }
        }
        let corners = [Corner(tool: "claude", isAwake: true, agents: 2, isRaging: true, hasAura: true, combo: 8),
                       Corner(tool: "codex", isAwake: true, hasAura: true, combo: 15, hasCrown: true),
                       Corner(tool: "antigravity", hasBelt: true)]
        let fight = Fight(seed: 3, isShow: true)
        fight.update(corners: corners, leader: 0, lava: 0)
        let places = ArenaPlace.Ground.allCases.flatMap { g in [ArenaPlace.Light.sun, .moon].map { ArenaPlace(ground: g, light: $0) } }
        var frames: [AnyView] = []
        for i in 0..<24 {
            for _ in 0..<25 { fight.step(40) }
            frames.append(AnyView(shot(fight, places[i / 4])))
        }
        fight.update(corners: corners, leader: 0, lava: 5)
        for _ in 0..<4 {
            for _ in 0..<20 { fight.step(40) }
            frames.append(AnyView(shot(fight, ArenaPlace(ground: .volcano, light: .redMoon))))
        }
        fight.update(corners: corners, leader: 1, lava: 0)
        for turn in [{ fight.rise(team: 0) }, { fight.passFlame(from: 0, to: 1) }, { fight.celebrate(team: 1) }] {
            turn()
            for _ in 0..<9 { fight.step(40) }
            frames.append(AnyView(shot(fight, ArenaPlace(ground: .ice, light: .moon))))
            for _ in 0..<12 { fight.step(40) }
            frames.append(AnyView(shot(fight, ArenaPlace(ground: .space, light: .moon))))
        }
        for (page, start) in stride(from: 0, to: frames.count, by: 12).enumerated() {
            let part = Array(frames[start..<min(start + 12, frames.count)])
            let sheet = Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<4, id: \.self) { row in
                    GridRow { ForEach(0..<3, id: \.self) { col in if row * 3 + col < part.count { part[row * 3 + col] } } }
                }
            }
            try Self.write(sheet.padding(6).background(.black), to: "\(dir)/sheet-\(page).png")
        }
    }

    /// The picture a click on the day's winner saves: `BURNRATE_ARENA_SHEET` as above.
    @Test func rendersCeremony() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_ARENA_SHEET"] else { return }
        let store = LiteStore()
        store.rehearse(SampleData.events())
        let standings = Standings(snapshot: store.snapshot, fighters: Standings.corners, at: .now)
        let marks = DayMarks(day: "", hardest: .init(tool: "claude", value: 2_400_000), combo: .init(tool: "codex", value: 31))
        let ceremony = try #require(Ceremony(standings, marks: { _ in marks }))
        let data = try #require(CeremonyCard.picture(ceremony, locale: Locale(identifier: "en")))
        try data.write(to: URL(fileURLWithPath: "\(dir)/ceremony.png"))
    }

    /// The first run's steps: `BURNRATE_TOUR_DIR=/tmp/tour`, with BURNRATE_MEDIA_LANG as above.
    @Test func rendersTour() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_TOUR_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        if lang != "en" { localizationOverride = Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) }
        defer { localizationOverride = nil }
        let name = "burnrate-lite-tour"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for step in LiteTour.Step.allCases {
            let tour = LiteTour(prefs: LitePreferences(defaults: defaults), folders: FolderAccess(defaults: defaults),
                                step: step, still: true) {}
            // Its switches and pickers are AppKit's, which ImageRenderer leaves out.
            let view = NSHostingView(rootView: tour.environment(\.locale, Locale(identifier: lang)))
            view.appearance = NSAppearance(named: .darkAqua)
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: image)
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: "\(dir)/\(lang)-\(step.rawValue + 1).png"))
        }
    }

    private static let noActions = LiteActions(openSettings: {}, openTour: {}, openHonours: {}, openWeek: {},
                                               readClaudeLimits: {}, savePicture: { _, _ in }, quit: {})

    /// The panel is short, and on a shorter screen the tools scroll inside the height it is given.
    @Test(arguments: [540.0, 2000]) func panelKeepsToItsHeight(_ most: Double) throws {
        let prefs = LitePreferences(defaults: try #require(UserDefaults(suiteName: "LiteRenders.height")))
        prefs.sampleData = true
        let store = LiteStore()
        store.rehearse(SampleData.events())
        let panel = LitePanel(store: store, prefs: prefs, folders: FolderAccess(defaults: .standard), keepAwake: KeepAwake(),
                              actions: Self.noActions,
                              maxHeight: most)
        let height = NSHostingController(rootView: panel).sizeThatFits(in: NSSize(width: 1000, height: 5000)).height
        #expect(height <= most && height < 620 && height > min(most, 560) - 30, "\(height)")
    }
}
