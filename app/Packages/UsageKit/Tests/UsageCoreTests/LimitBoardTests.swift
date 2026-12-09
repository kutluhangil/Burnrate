import Foundation
import Testing
@testable import UsageCore

struct LimitBoardTests {
    private func snapshot() throws -> Snapshot {
        try Snapshot.decoder().decode(Snapshot.self, from: Data(contentsOf: SnapshotTests.fixture))
    }

    private func quota(_ providers: String) throws -> QuotaReport {
        let line = #"{"type":"quota","fetched_at":"2026-12-03T15:00:00Z","providers":["# + providers + "]}"
        guard case .quota(let q)? = CoreEvent.decode(Data(line.utf8)) else { throw CocoaError(.coderReadCorrupt) }
        return q
    }

    @Test func foldsFixtureLimits() throws {
        let cards = LimitBoard.cards(limits: try snapshot().measuredLimits, quota: nil)
        #expect(cards.map(\.id) == ["claude/session", "claude/weekly", "codex/weekly",
                                    "antigravity/model:gemini-3.8-pro-high", "copilot/monthly"])
        // The plan estimate beats a reading of a month that has since started over.
        let copilot = try #require(cards.last)
        #expect(copilot.source == .estimate && copilot.usedPercent == 20 && copilot.plan == "pro")
        #expect(cards[1].pace?.risk == "over")
        #expect(LimitBoard.tightest(cards)?.id == "antigravity/model:gemini-3.8-pro-high")
    }

    @Test func networkFillsGapsButNeverBeatsAReadingHere() throws {
        let report = try quota("""
            {"id":"claude","state":"ok","plan":"max","windows":[\
            {"id":"session","label":"5-hour session","used_percent":10},\
            {"id":"weekly_opus","label":"Week, Opus","used_percent":30,"resets_at":"2026-12-08T00:00:00Z"}]},\
            {"id":"copilot","state":"ok","windows":[{"id":"monthly","label":"Month","used_percent":55}]},\
            {"id":"codex","state":"expired","windows":[{"id":"weekly","label":"Week","used_percent":99}]}
            """)
        let cards = LimitBoard.cards(limits: try snapshot().measuredLimits, quota: report)
        let byID = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        #expect(byID["claude/session"]?.source == .measured && byID["claude/session"]?.usedPercent == 44)
        #expect(byID["claude/weekly_opus"]?.source == .network)
        #expect(byID["copilot/monthly"]?.source == .network && byID["copilot/monthly"]?.usedPercent == 55)
        #expect(byID["codex/weekly"]?.usedPercent == 68)
        #expect(cards.map(\.id).prefix(3) == ["claude/session", "claude/weekly", "claude/weekly_opus"])
    }

    @Test func cardsKeepWhatEachWindowSpentAndItsLength() throws {
        let cards = LimitBoard.cards(limits: try snapshot().measuredLimits, quota: nil)
        let weekly = try #require(cards.first { $0.id == "claude/weekly" })
        #expect(weekly.minutes == 10080 && weekly.spend.count == 3 && weekly.spend[0].cost == 182.57)
        #expect(weekly.observedAt != nil)
        let reset = try #require(weekly.resetsAt)
        #expect(weekly.elapsed(at: reset.addingTimeInterval(-3.5 * 86400)) == 0.5)
        #expect(weekly.elapsed(at: reset.addingTimeInterval(60)) == nil)
    }

    @Test func networkWindowsGetTheirUsualLength() throws {
        let report = try quota(#"{"id":"claude","state":"ok","windows":[{"id":"weekly_opus","label":"Week, Opus","used_percent":30}]}"#)
        let card = try #require(LimitBoard.cards(limits: [], quota: report).first)
        #expect(card.minutes == 10080 && card.spend.isEmpty)
        let priced = try #require(LimitBoard.cards(limits: [], quota: report,
                                                   quotaSpend: try snapshot().spendOfQuotaWindows).first)
        #expect(priced.spend.first?.cost == 120.4)
    }

    @Test func tightestSkipsEstimatesAndOldReadings() throws {
        let cards = [
            LimitCard(provider: "copilot", window: "monthly", label: "Month", usedPercent: 99, resetsAt: nil,
                      source: .estimate, pace: nil, plan: "pro"),
            LimitCard(provider: "codex", window: "weekly", label: "Week", usedPercent: 98, resetsAt: nil,
                      source: .stale, pace: nil, plan: nil),
        ]
        #expect(LimitBoard.tightest(cards) == nil)
    }

    @Test func planFlag() {
        #expect(PlanCatalog.flag([:]) == nil)
        #expect(PlanCatalog.flag(["copilot": "pro", "claude": "max-5x"]) == "claude=max-5x,copilot=pro")
        #expect(PlanCatalog.flag(["claude": "ultra", "codex": "pro"]) == nil)
        #expect(PlanCatalog.label(provider: "copilot", plan: "pro-plus") == "Pro+")
    }
}
