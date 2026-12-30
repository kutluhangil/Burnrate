import AppKit
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// The week's card.
@MainActor
struct WeekTests {
    /// 2026-11-23 and 2026-11-30 are Mondays.
    @Test func aWeekGoesFromMondayToSunday() throws {
        let days = ["2026-11-22": ["codex": 90], "2026-11-23": ["codex": 5], "2026-11-24": ["codex": 5], "2026-11-29": ["claude": 900],
                    "2026-11-30": ["claude": 7, "codex": 3]]
        let s = try ArenaScoreTests.snapshot(days, at: "2026-12-03T10:00:00+03:00"), calendar = ArenaScoreTests.istanbul
        let marks = ["2026-11-24": DayMarks(day: "2026-11-24", hardest: .init(tool: "codex", value: 4)),
                     "2026-11-30": DayMarks(day: "2026-11-30", hardest: .init(tool: "claude", value: 6))]
        func week(_ back: Int) -> WeekReport? {
            WeekReport(snapshot: s, back: back, marks: { marks[$0] }, at: s.generatedAt, calendar: calendar)
        }
        // Two days beat one, however large.
        let last = try #require(week(1))
        #expect(last.sides.map(\.tool) == ["codex", "claude"] && last.winner?.days == 2 && last.tokens == 910 && !last.isOpen)
        #expect(last.days.map(\.tool) == ["codex", "codex", nil, nil, nil, nil, "claude"] && last.hardest?.value == 4)
        #expect(LiteBoard.key(last.monday, calendar) == "2026-11-23" && LiteBoard.key(last.sunday, calendar) == "2026-11-29")
        let this = try #require(week(0))
        #expect(this.isOpen && this.winner?.tool == "claude" && this.tokens == 10 && this.hardest?.value == 6)
        #expect(week(2)?.tokens == 90 && week(3) == nil)
    }

    /// The card and its window: `BURNRATE_WEEK_DIR=/tmp/week`, with BURNRATE_MEDIA_LANG as for the screenshots.
    @Test func rendersWeek() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["BURNRATE_WEEK_DIR"] else { return }
        let lang = env["BURNRATE_MEDIA_LANG"] ?? "en"
        if lang != "en" { localizationOverride = Bundle.module.path(forResource: lang, ofType: "lproj").flatMap(Bundle.init(path:)) }
        defer { localizationOverride = nil }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let store = LiteStore(), locale = Locale(identifier: lang)
        store.rehearse(SampleData.events())
        let marks = DayMarks(day: "", hardest: .init(tool: "claude", value: 2_400_000))
        let report = try #require(WeekReport(snapshot: store.snapshot, back: 1, marks: { _ in marks }, at: .now))
        let dollars = CurrencyDisplay(code: "USD", rate: 1)
        for showsCost in [true, false] {
            let data = try #require(WeekCard(report: report, currency: dollars, showsCost: showsCost).picture(locale))
            try data.write(to: URL(fileURLWithPath: "\(dir)/\(lang)-card-\(showsCost).png"))
        }
        let defaults = try #require(UserDefaults(suiteName: "burnrate-week-renders"))
        let window = WeekView(store: store, prefs: LitePreferences(defaults: defaults)) { _, _ in }
        let view = NSHostingView(rootView: window.environment(\.locale, locale))
        view.appearance = NSAppearance(named: .darkAqua)
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        try #require(image.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "\(dir)/\(lang)-window.png"))
    }
}
