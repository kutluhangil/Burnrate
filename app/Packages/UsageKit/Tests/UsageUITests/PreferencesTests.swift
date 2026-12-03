import AppKit
import Foundation
import Testing
@testable import UsageCore
@testable import UsageUI

@MainActor
struct PreferencesTests {
    func fresh() -> UserDefaults {
        let name = "usageai-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func defaultsAndCoreFlags() {
        let prefs = Preferences(defaults: fresh())
        #expect(prefs.character == .bit && prefs.menuText == .todayCost && prefs.coreFlags == ["--no-fx"])
        prefs.currency = "TRY"
        #expect(prefs.coreFlags.isEmpty)
        prefs.refreshPrices = false
        prefs.disabledProviders = ["gemini", "codex"]
        #expect(prefs.coreFlags == ["--offline", "--disable", "codex,gemini"])
        prefs.manualRates["TRY"] = 40
        #expect(prefs.display(fx: nil) == CurrencyDisplay(code: "TRY", rate: 40))
    }

    @Test func persists() {
        let d = fresh()
        let a = Preferences(defaults: d)
        a.character = .orbit
        a.subscriptions = ["claude": 200, "codex": 20]
        let b = Preferences(defaults: d)
        #expect(b.character == .orbit && b.monthlySubscription == 220)
    }

    @Test func storeTracksEvents() {
        let store = UsageStore()
        var done = 0
        store.onDone = { _ in done += 1 }
        let now = Date()
        store.handle(.activity([LiveSession(provider: "codex", project: "A", state: "working", startedAt: now, lastEventAt: now),
                                LiveSession(provider: "claude", project: "B", state: "idle", startedAt: now, lastEventAt: now)]))
        #expect(store.isWorking && store.leadProvider == "codex")
        store.handle(.done(TurnDone(provider: "codex", project: "A", durationS: 10)))
        #expect(store.doneCount == 1 && done == 1)
        store.handle(.activity([]))
        #expect(!store.isWorking)
    }

    @Test func rendererAlwaysHasWidth() {
        for kind in Mascot.allCases {
            let image = MenuBarRenderer.image(kind: kind, state: SpriteState(phase: 0.3, working: true), text: nil)
            #expect(image.size.width >= 18)
        }
        let withText = MenuBarRenderer.image(kind: .bit, state: SpriteState(), text: "$12.40")
        #expect(withText.size.width > 40)
    }
}
