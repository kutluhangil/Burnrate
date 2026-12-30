import AppKit
import SwiftUI
import Testing
@testable import LiteUI
@testable import UsageCore

/// What the app leaves for the widget, and what the widget makes of it later.
@MainActor
struct WidgetTests {
    private static func brief(_ tokens: [String: Int], session: Double? = nil, at: String) throws -> WidgetBrief {
        let store = LiteStore(), name = "burnrate-widget-tests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let s = try ArenaScoreTests.snapshot(["2026-12-03": tokens], at: at, session: session)
        store.handle(.snapshot(s))
        return try #require(WidgetBrief(store: store, prefs: LitePreferences(defaults: defaults), at: s.generatedAt,
                                        calendar: ArenaScoreTests.istanbul))
    }

    @Test func aBriefSurvivesItsFile() throws {
        let brief = try Self.brief(["claude": 1_250_000, "codex": 90_000], session: 92, at: "2026-12-03T10:00:00+03:00")
        let note = WidgetNote(at: .now, brief: brief)
        #expect(brief.sides.map(\.points) == [12, 0, 0] && brief.leader == "claude" && brief.sides[0].limits.first?.used == 92)
        #expect(try JSONDecoder().decode(WidgetNote.self, from: JSONEncoder().encode(note)) == note)
    }

    @Test func smallChangesWaitAndNewsDoesNot() throws {
        func read(_ tokens: [String: Int], _ session: Double) throws -> WidgetBrief {
            try Self.brief(tokens, session: session, at: "2026-12-03T10:00:00+03:00")
        }
        let old = try read(["claude": 1_200_000], 60)
        #expect(old.isNews(since: nil))
        #expect(try !read(["claude": 1_900_000], 70).isNews(since: old))
        #expect(try read(["claude": 1_900_000], 91).isNews(since: old))
        #expect(try read(["claude": 1_200_000, "codex": 2_000_000], 60).isNews(since: old))
    }

    @Test func aNewDayStartsFromNothing() throws {
        let calendar = ArenaScoreTests.istanbul
        let written = try Date("2026-12-03T22:00:00+03:00", strategy: .iso8601)
        let note = WidgetNote(at: written, brief: try Self.brief(["claude": 1_200_000], session: 40, at: "2026-12-03T22:00:00+03:00"))
        let turns = note.turns(from: written, calendar: calendar)
        #expect(try turns == ["2026-12-03T22:00:00+03:00", "2026-12-03T23:00:00+03:00", "2026-12-04T00:00:00+03:00"].map {
            try Date($0, strategy: .iso8601)
        })
        #expect(note.brief(at: turns[1], calendar: calendar).sides[0].points == 12)
        let next = note.brief(at: turns[2], calendar: calendar)
        #expect(next.sides[0].points == 0 && next.leader == nil && next.total == note.brief.nothing)
        // The limit started over, and nobody has said yet what was used since.
        let reset = try Date("2027-01-01T00:00:00+03:00", strategy: .iso8601)
        #expect(next.sides[0].limits.count == 1 && note.brief(at: reset, calendar: calendar).sides[0].limits.isEmpty)
    }

    /// Both sizes in every state: `BURNRATE_WIDGET_DIR=/tmp/widget`.
    @Test func rendersWidgets() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_WIDGET_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let store = LiteStore(), now = Date.now
        store.rehearse(SampleData.events())
        let defaults = try #require(UserDefaults(suiteName: "burnrate-widget-renders"))
        let brief = try #require(WidgetBrief(store: store, prefs: LitePreferences(defaults: defaults)))
        let asleep = WidgetNote(at: now, brief: brief).brief(at: now.addingTimeInterval(86400))
        let sheet = VStack(alignment: .leading, spacing: 16) {
            ForEach(Array([brief, brief, brief, asleep, nil].enumerated()), id: \.offset) { i, brief in
                HStack(spacing: 16) {
                    ForEach([false, true], id: \.self) { isWide in
                        WidgetFace(brief: brief, date: now.addingTimeInterval(Double(i) * 86400), isWide: isWide)
                            .frame(width: isWide ? 364 : 170, height: 170)
                            .background(WidgetFace.background).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }
            }
        }
        let renderer = ImageRenderer(content: sheet.padding(20).background(Color(white: 0.4)))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: "\(dir)/widgets.png"))
    }
}
