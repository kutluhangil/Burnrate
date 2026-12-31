import AppKit
import MacVitals
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// The App Store screenshots (2880 × 1800, English): the real panel with the sample data, in front of the
/// scenes in `assets/lite-store/`. Runs only when BURNRATE_MEDIA_DIR is set:
/// `BURNRATE_MEDIA_DIR=/tmp/lite swift test --filter rendersScreenshots`
@MainActor
struct LiteRenders {
    private struct Shot {
        let file: String
        let title: String
        let line: String
        /// A picture in `assets/lite-store/`.
        let scene: String
        /// How much darker the side with the words is.
        let shade: Double
        /// A day of January 2027, each another arena.
        let day: Int
        let hour: Int
        let thisHour: Double
        var currency = "USD"
        var tokens = false
        var awake = false
        var period = "today"
        var screen = ScreenTint.color
        /// Seconds into the fight.
        var rehearsal = 0.0
        var isLevels = false
        var prices: [String] = []
    }

    private static let shots = [
        Shot(file: "1-fight", title: "YOUR TOKENS\nFIGHT",
             line: "Your AI coding tools battle for the day. Every blow is usage from your own logs.",
             scene: "dojo", shade: 0.35, day: 14, hour: 9, thisHour: 1.2, rehearsal: 25),
        Shot(file: "2-limits", title: "KNOW YOUR\nLIMITS",
             line: "See how much of each 5-hour and 7-day limit is used, and when it resets.",
             scene: "night", shade: 0.62, day: 15, hour: 15, thisHour: 7.1, period: "week", rehearsal: 34),
        Shot(file: "3-cost", title: "SEE THE\nCOST",
             line: "What your tokens would cost at public API prices, in dollars, euros or Turkish lira.",
             scene: "market", shade: 0.6, day: 16, hour: 17, thisHour: 2, currency: "EUR", period: "month",
             rehearsal: 12, prices: ["USD", "EUR", "TRY"]),
        Shot(file: "4-levels", title: "LEVEL UP,\nBEAT THE BOSS",
             line: "Belts, coats and twelve badges, and a new boss to bring down every week.",
             scene: "volcano", shade: 0.1, day: 13, hour: 9, thisHour: 3, isLevels: true),
        Shot(file: "5-awake", title: "KEEP YOUR\nMAC AWAKE",
             line: "Click the cup before a long task. Amber, green and ice displays wait in Settings.",
             scene: "roofs", shade: 0.1, day: 17, hour: 21, thisHour: 0, tokens: true, awake: true, screen: .green, rehearsal: 31),
    ]

    @Test func rendersScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_MEDIA_DIR"] else { return }
        _ = NSApplication.shared
        localizationOverride = Bundle.module.path(forResource: "en", ofType: "lproj").flatMap(Bundle.init(path:))
        defer { localizationOverride = nil }
        let name = "tokenjutsu-media"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        for shot in Self.shots {
            let prefs = LitePreferences(defaults: defaults)
            prefs.sampleData = true
            prefs.measure = shot.tokens ? .tokens : .cost
            prefs.currency = shot.currency
            prefs.period = shot.period
            prefs.screen = shot.screen
            let awake = KeepAwake()
            awake.set(shot.awake)
            defer { awake.set(false) }
            let time = DateComponents(year: 2027, month: 1, day: shot.day, hour: shot.hour, minute: 41)
            let clock = try #require(Calendar.current.date(from: time))
            let store = LiteStore()
            store.rehearse(SampleData.events(at: clock, thisHour: shot.thisHour))
            let window: AnyView = if shot.isLevels {
                AnyView(HonoursView(store: store, prefs: prefs, clock: clock)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
            } else {
                AnyView(LitePanel(store: store, prefs: prefs, folders: FolderAccess(defaults: defaults), keepAwake: awake,
                                  actions: Self.noActions, clock: clock, rehearsal: shot.rehearsal))
            }
            let cost = store.snapshot?.periods[shot.period]?.cost ?? 0
            let prices = shot.prices.map {
                Format.money(cost, in: .resolve(code: $0, manual: nil, fx: store.snapshot?.fx), locale: Locale(identifier: "en_US"))
            }
            try Self.write(try Self.page(shot, prices: prices, window: window), to: "\(dir)/\(shot.file).png")
        }
    }

    private static func page(_ shot: Shot, prices: [String], window: AnyView) throws -> some View {
        let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../../../../assets/lite-store")
        let scene = try #require(NSImage(contentsOf: art.appending(path: "\(shot.scene).jpg")))
        let size = NSHostingController(rootView: window.fixedSize()).view.fittingSize
        let scale = min(790 / size.height, 1.4)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 34) {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(shot.title.split(separator: "\n"), id: \.self) { PixelText(text: String($0), pixel: 8) }
                }
                Text(verbatim: shot.line).font(.system(size: 27, weight: .medium)).foregroundStyle(Color(white: 0.92)).lineSpacing(6)
                    .frame(width: 560, alignment: .leading)
                if !prices.isEmpty {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(prices, id: \.self) { PixelText(text: $0, pixel: 5.5, color: Ink.sun) }
                    }
                }
            }
            Spacer(minLength: 0)
            window.fixedSize().scaleEffect(scale).frame(width: size.width * scale, height: size.height * scale)
                .shadow(color: .black.opacity(0.6), radius: 40, y: 18)
        }
        .padding(.leading, 90)
        .padding(.trailing, 100)
        .frame(width: 1440, height: 900)
        .background {
            ZStack {
                Image(nsImage: scene).resizable().interpolation(.high).scaledToFill().frame(width: 1696, height: 954)
                    .frame(width: 1440, height: 900, alignment: .trailing).clipped()
                LinearGradient(colors: [.black.opacity(shot.shade), .black.opacity(shot.shade * 0.8), .clear],
                               startPoint: .leading, endPoint: .trailing)
            }
        }
        .environment(\.locale, Locale(identifier: "en_US"))
    }

    private static func write(_ view: some View, to path: String, scale: CGFloat = 2) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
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

    /// The first run's steps and Settings: `BURNRATE_TOUR_DIR=/tmp/tour`, with BURNRATE_MEDIA_LANG as above.
    @Test func rendersTour() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_TOUR_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        if lang != "en" { localizationOverride = Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) }
        defer { localizationOverride = nil }
        let name = "tokenjutsu-tour"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        // Their switches and pickers are AppKit's, which ImageRenderer leaves out.
        func write(_ window: some View, _ file: String) throws {
            let view = NSHostingView(rootView: window.environment(\.locale, Locale(identifier: lang)))
            view.appearance = NSAppearance(named: .darkAqua)
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: image)
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: "\(dir)/\(lang)-\(file).png"))
        }
        let prefs = LitePreferences(defaults: defaults), folders = FolderAccess(defaults: defaults)
        for step in LiteTour.Step.allCases {
            try write(LiteTour(prefs: prefs, folders: folders, step: step, still: true) {}, "\(step.rawValue + 1)")
        }
        try write(LiteSettings(prefs: prefs, folders: folders) {}, "settings")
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
