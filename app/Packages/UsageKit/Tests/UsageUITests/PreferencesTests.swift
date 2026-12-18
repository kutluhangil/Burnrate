import AppKit
import Foundation
import Testing
@testable import UsageCore
@testable import UsageUI

@MainActor
final class PreferencesTests {
    private var suites: [String] = []

    deinit { suites.forEach(UserDefaults.removeTestSuite) }

    func fresh() -> UserDefaults {
        let name = UserDefaults.testSuiteName("burnrate-test")
        suites.append(name)
        let d = UserDefaults(suiteName: name)!
        d.removeTestSuite(name)
        return d
    }

    @Test func defaultsAndCoreFlags() {
        let prefs = Preferences(defaults: fresh())
        #expect(prefs.character == .claude && prefs.menuText == .todayCost && prefs.coreFlags == ["--no-fx"])
        prefs.currency = "TRY"
        #expect(prefs.coreFlags.isEmpty)
        prefs.refreshPrices = false
        prefs.disabledProviders = ["gemini", "codex"]
        #expect(prefs.coreFlags == ["--offline", "--disable", "codex,gemini"])
        prefs.disabledProviders = []
        prefs.plans = ["copilot": "pro", "claude": "max-5x"]
        #expect(prefs.coreFlags == ["--offline", "--plan", "claude=max-5x,copilot=pro"])
        #expect(prefs.limitAlerts)
        // The Mac section is on and open; the menu bar temperature and Docker are opt-in.
        #expect(prefs.showMac && prefs.macOpen && !prefs.menuTemperature && !prefs.showDocker)
        #expect(prefs.panelOrder == PanelTile.allCases && prefs.hiddenTiles == PanelTile.hiddenByDefault)
        prefs.manualRates["TRY"] = 40
        #expect(prefs.display(fx: nil) == CurrencyDisplay(code: "TRY", rate: 40))
    }

    @Test func persists() {
        let d = fresh()
        let a = Preferences(defaults: d)
        a.character = .none
        a.showWorkingText = false
        a.showWorkingTimer = true
        a.subscriptions = ["claude": 200, "codex": 20]
        a.plans = ["claude": "pro"]
        a.limitAlerts = false
        a.showMac = false
        a.macOpen = false
        a.menuTemperature = true
        a.showDocker = true
        a.panelOrder = [.mac] + PanelTile.allCases.filter { $0 != .mac }
        let b = Preferences(defaults: d)
        #expect(b.character == .none && !b.showWorkingText && b.showWorkingTimer && b.monthlySubscription == 220)
        #expect(b.plans == ["claude": "pro"] && !b.limitAlerts)
        #expect(!b.showMac && !b.macOpen && b.menuTemperature && b.showDocker)
        #expect(b.visibleTiles.first == .cost && b.panelOrder.first == .mac)
    }

    @Test func layoutCarriesOverTheOldSwitches() {
        let d = fresh()
        d.set(true, forKey: "showProjects")
        d.set(false, forKey: "showMac")
        d.set(true, forKey: "showDocker")
        let prefs = Preferences(defaults: d)
        // Docker starts off even where its old switch was on by default.
        #expect(prefs.hiddenTiles == [.mac, .docker, .coverage])
        prefs.resetLayout()
        #expect(prefs.hiddenTiles == PanelTile.hiddenByDefault && prefs.panelOrder == PanelTile.allCases)
    }

    @Test func storedOrderKeepsNewTilesInPlace() {
        // A partial order with a duplicate and an unknown name.
        let order = PanelTile.order(from: ["sessions", "cost", "tools", "cost", "gone"])
        // Each missing box goes after the one it follows by default.
        #expect(order == [.sessions, .mac, .docker, .coverage, .cost, .limits, .tokens, .active, .spend, .tools, .projects])
    }

    @Test func halfTilesShareARow() {
        #expect(PanelTile.rows([.cost, .tokens, .active, .spend]) == [[.cost], [.tokens, .active], [.spend]])
        #expect(PanelTile.rows([.tokens, .spend, .active]) == [[.tokens], [.spend], [.active]])
        #expect(PanelTile.rows([.active, .tokens]) == [[.active, .tokens]])
    }

    @Test func upgradesLegacyMascotNames() {
        #expect(Mascot.fromStored("bit") == .claude)
        #expect(Mascot.fromStored("auto") == .claude)
        #expect(Mascot.fromStored("levitate") == .claude)
        #expect(Mascot.fromStored("none") == .none)
        #expect(Mascot.fromStored(nil) == .claude)
    }

    @Test func workingStatusFormatsSideBySide() {
        #expect(WorkingStatus.englishVerbs.count == 40)
        #expect(WorkingStatus.turkishVerbs.count == 40)
        let start = Date(timeIntervalSince1970: 100)
        let v1 = WorkingStatus.verb(startedAt: start, now: start.addingTimeInterval(1), language: .tr)
        let v2 = WorkingStatus.verb(startedAt: start, now: start.addingTimeInterval(5), language: .tr)
        #expect(v1 != v2)
        #expect(WorkingStatus.elapsed(since: start, now: start.addingTimeInterval(42)) == "0:42")
        #expect(WorkingStatus.elapsed(since: start, now: start.addingTimeInterval(3725)) == "1:02:05")
        #expect(WorkingStatus.elapsed(since: start, now: start.addingTimeInterval(-10)) == "0:00")

        let v42 = WorkingStatus.verb(startedAt: start, now: start.addingTimeInterval(42), language: .tr)
        let label = WorkingStatus.menuLabel(
            base: "$10,60",
            startedAt: start,
            now: start.addingTimeInterval(42),
            options: WorkingStatus.Options(showText: true, showTimer: true, language: .tr)
        )
        #expect(label == "$10,60 · \(v42) 0:42")
        let onlyLive = WorkingStatus.menuLabel(
            base: nil,
            startedAt: start,
            now: start.addingTimeInterval(42),
            options: WorkingStatus.Options(showText: true, showTimer: false, language: .en)
        )
        #expect(onlyLive == WorkingStatus.verb(startedAt: start, now: start.addingTimeInterval(42), language: .en))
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
        for working in [false, true] {
            let clip = MenuBarSprites.clipInfo(working: working, provider: "claude")
            #expect(clip.frames == 43 && clip.fps == 12)
            for kind in Mascot.allCases {
                let image = MenuBarRenderer.image(kind: kind, state: SpriteState(phase: 0.3, working: working), text: nil)
                #expect(image.size.width >= 22 && image.size.height == 22)
            }
        }
        // The slot is as wide as the widest clip, so the text does not move when the clip changes.
        let idle = MenuBarRenderer.image(kind: .claude, state: SpriteState(working: false), text: "$1")
        let busy = MenuBarRenderer.image(kind: .claude, state: SpriteState(working: true), text: "$1")
        #expect(idle.size.width == busy.size.width)
        let withText = MenuBarRenderer.image(kind: .claude, state: SpriteState(), text: "$12.40")
        #expect(withText.size.width > 40)
        // A drawn frame comes from the scaled-frame cache: drawing it twice gives the same pixels.
        let rep1 = withText.bitmapRepresentation(), rep2 = withText.bitmapRepresentation()
        #expect(rep1 != nil && rep1 == rep2)
    }

    @Test func characterSavesFramesUnlessSmooth() {
        #expect(MenuBarSprites.stride(working: true, smooth: true) == 1)
        #expect(MenuBarSprites.stride(working: true, smooth: false) == 2)
        #expect(MenuBarSprites.stride(working: false, smooth: false) == 6)
        #expect(MenuBarSprites.stride(working: true, smooth: true, displays: 1, fps: 12) == 1)
        #expect(MenuBarSprites.stride(working: true, smooth: true, displays: 3, fps: 12) == 2)
        #expect(MenuBarSprites.stride(working: true, smooth: false, displays: 3, fps: 12) == 2)
        #expect(MenuBarSprites.stride(working: false, smooth: false, displays: 3, fps: 12) == 6)
        let defaults = fresh()
        let prefs = Preferences(defaults: defaults)
        #expect(prefs.smoothCharacter == false)
        prefs.smoothCharacter = true
        #expect(Preferences(defaults: defaults).smoothCharacter)
    }
}

private extension NSImage {
    func bitmapRepresentation() -> Data? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }
}
