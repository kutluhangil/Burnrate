import Foundation
import Testing
@testable import LiteUI
@testable import UsageCore

/// The notification at 90 % of a limit.
@MainActor
struct LimitWarningTests {
    private static let at = "2026-12-03T10:00:00+03:00"
    private static let us = Locale(identifier: "en_US")

    private static func snapshot(_ used: Double, source: String = "statusline", confidence: String = "measured",
                                 resets: String = "2026-12-03T12:10:00+03:00", runsOut: String? = nil) throws -> Snapshot {
        var window: [String: Any] = ["id": "session", "label": "5 hours", "minutes": 300, "used_percent": used,
                                     "confidence": confidence, "resets_at": resets]
        if let runsOut { window["pace"] = ["projected_percent": 140, "risk": "over", "exhausts_at": runsOut] as [String: Any] }
        let limit: [String: Any] = ["id": "claude", "source": source, "observed_at": at, "windows": [window]]
        return try ArenaScoreTests.snapshot([:], at: at, limits: [limit])
    }

    @Test func saysHowLongTheLimitLasts() throws {
        func text(_ s: Snapshot) -> [String] {
            LimitWarning.due(in: s, at: s.generatedAt, locale: Self.us).flatMap { [$0.title, $0.body] }
        }
        #expect(try text(Self.snapshot(92.6, runsOut: "2026-12-03T10:40:00+03:00"))
                == ["Claude: 5-hour limit runs out in 40m", "92% is used. It starts over in 2h 10m."])
        // It lasts until the reset, so there is nothing to run out.
        #expect(try text(Self.snapshot(91, runsOut: "2026-12-03T12:30:00+03:00"))
                == ["Claude: 5-hour limit is at 91%", "It starts over in 2h 10m."])
        #expect(try text(Self.snapshot(100)) == ["Claude: 5-hour limit is used up", "It starts over in 2h 10m."])
    }

    @Test func speaksTurkish() throws {
        let turkish = try #require(Bundle.module.path(forResource: "tr", ofType: "lproj").flatMap(Bundle.init(path:)))
        let name = "Claude: " + String(localized: "5-hour limit", bundle: turkish)
        #expect(String(localized: "\(name) runs out in \("40dk")", bundle: turkish) == "Claude: 5 saatlik limit 40dk sonra dolacak")
        #expect(String(localized: "\("92")% is used.", bundle: turkish) == "%92 kullanıldı.")
    }

    @Test func onlyAFreshReadingWarns() throws {
        func count(_ s: Snapshot) -> Int { LimitWarning.due(in: s, at: s.generatedAt).count }
        #expect(try count(Self.snapshot(90)) == 1 && count(Self.snapshot(89.9)) == 0)
        #expect(try count(Self.snapshot(97, source: "plan", confidence: "derived")) == 0)
        #expect(try count(Self.snapshot(97, resets: "2026-12-03T09:00:00+03:00")) == 0)
    }

    @Test func warnsOnceUntilTheReset() throws {
        let name = "burnrate-warning-tests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        func warnings(_ store: LiteStore, _ s: Snapshot) -> Int {
            store.handle(.snapshot(s))
            return store.takeWarnings().count
        }
        let store = LiteStore(defaults: defaults)
        #expect(try warnings(store, Self.snapshot(91)) == 1)
        #expect(try warnings(store, Self.snapshot(95, resets: "2026-12-03T12:10:04+03:00")) == 0)
        #expect(try warnings(LiteStore(defaults: defaults), Self.snapshot(96)) == 0)
        #expect(try warnings(store, Self.snapshot(93, resets: "2026-12-03T17:10:00+03:00")) == 1)
        // Made-up usage warns of nothing.
        store.rehearse([.snapshot(try Self.snapshot(99, resets: "2026-12-03T23:00:00+03:00"))])
        #expect(store.takeWarnings().isEmpty)
    }
}
