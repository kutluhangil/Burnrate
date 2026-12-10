import Foundation
import Testing
@testable import UsageCore
@testable import UsageUI

@MainActor
struct ProviderPageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func card(_ window: String, used: Double, minutes: Int? = 300, resetIn: TimeInterval? = 3600,
                      source: LimitCard.Source = .measured, exhaustsIn: TimeInterval? = nil) -> LimitCard {
        LimitCard(provider: "claude", window: window, label: window, usedPercent: used,
                  resetsAt: resetIn.map { now.addingTimeInterval($0) }, source: source,
                  pace: exhaustsIn.map { Snapshot.Pace(projectedPercent: 120, risk: "over", exhaustsAt: now.addingTimeInterval($0)) },
                  plan: nil, minutes: minutes)
    }

    @Test func verdictPutsAReachedLimitFirst() {
        let v = ProviderVerdict.of([card("session", used: 40, exhaustsIn: 600), card("weekly", used: 100, resetIn: 86400)], now: now)
        #expect(v.tone == .out)
    }

    @Test func verdictWarnsOnlyWhenThePaceRunsOutBeforeTheReset() {
        #expect(ProviderVerdict.of([card("session", used: 70, exhaustsIn: 1800)], now: now).tone == .warn)
        #expect(ProviderVerdict.of([card("session", used: 70, exhaustsIn: 7200)], now: now).tone == .calm)
        #expect(ProviderVerdict.of([card("session", used: 70, exhaustsIn: -60)], now: now).tone == .calm)
    }

    @Test func verdictWithoutReadings() {
        #expect(ProviderVerdict.of([], now: now).tone == .quiet)
        #expect(ProviderVerdict.of([card("session", used: 20, source: .estimate)], now: now).tone == .quiet)
    }

    @Test func paceGapComparesUseWithTimeGone() throws {
        // A 5-hour window resetting in an hour is 80% through.
        let ahead = try #require(LimitText.paceGap(card("session", used: 95), now: now))
        #expect(ahead.warn)
        let reserve = try #require(LimitText.paceGap(card("session", used: 50), now: now))
        #expect(!reserve.warn)
        #expect(LimitText.paceGap(card("session", used: 50, resetIn: -60), now: now) == nil)
        #expect(LimitText.paceGap(card("session", used: 50, source: .estimate), now: now) == nil)
    }

    @Test func pageFollowsTheWorkingTool() {
        #expect(PanelPage.initial(working: "codex", follow: true) == "codex")
        #expect(PanelPage.initial(working: "codex", follow: false) == PanelPage.overview)
        #expect(PanelPage.initial(working: "gemini", follow: true) == PanelPage.overview)
        #expect(PanelPage.initial(working: nil, follow: true) == PanelPage.overview)
    }

    @Test func tabsShowWhatTheTightestReadingLeaves() {
        let left = PanelView.left([card("session", used: 30), card("weekly", used: 75), card("x", used: 99, source: .estimate)])
        #expect(left["claude"] == 0.25)
    }

    @Test func antigravityGroupsKeepTheirNames() {
        let a = LimitCard(provider: "antigravity", window: "gemini-5h", label: "Gemini, 5 hours", usedPercent: 10,
                          resetsAt: nil, source: .network, pace: nil, plan: nil)
        let b = LimitCard(provider: "antigravity", window: "3p-5h", label: "Claude and GPT, 5 hours", usedPercent: 10,
                          resetsAt: nil, source: .network, pace: nil, plan: nil)
        #expect(LimitText.windowTitle(a) != LimitText.windowTitle(b))
        #expect(LimitText.windowTitle(card("session", used: 1)) == L("Session"))
    }
}
