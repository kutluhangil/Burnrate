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
    }

    private static let shots = [
        Shot(file: "1-day",
             title: ["en": "Your AI usage,\nas weather", "tr": "Yapay zekâ kullanımın,\nhava durumu gibi"],
             line: ["en": "Quiet hours are sunny. The hills on the horizon are your last 24 hours.",
                    "tr": "Sakin saatler güneşli. Ufuktaki tepeler son 24 saatin."],
             hour: 10, thisHour: 1.2),
        Shot(file: "2-busy",
             title: ["en": "A busy hour\nbrings rain", "tr": "Yoğun saatte\nyağmur yağar"],
             line: ["en": "Every hour is measured against your own usual one, in dollars, euros or lira.",
                    "tr": "Her saat senin olağan saatinle karşılaştırılır; dolar, euro ya da lira."],
             hour: 15, thisHour: 7.1, period: "week"),
        Shot(file: "3-night",
             title: ["en": "Keep the Mac awake\nwhile agents work", "tr": "Araçlar çalışırken\nMac uyumasın"],
             line: ["en": "Click the cup and it fills. Click again and the Mac sleeps as usual.",
                    "tr": "Fincana tıkla, dolsun. Yeniden tıkla, Mac her zamanki gibi uyusun."],
             hour: 22, thisHour: 0, tokens: true, awake: true),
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
                panel.scaleEffect(1.15).frame(width: 460, height: 820)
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
}
