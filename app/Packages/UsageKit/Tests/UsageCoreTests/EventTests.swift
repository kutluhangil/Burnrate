import Foundation
import Testing
@testable import UsageCore

struct EventTests {
    @Test func activityCarriesSubAgentsAndTheModelsPrice() throws {
        let line = #"{"type":"activity","sessions":[{"provider":"claude","project":"p","state":"working","#
            + #""started_at":"2026-12-03T10:00:00Z","last_event_at":"2026-12-03T10:01:00Z","output_price":20}],"agents":{"claude":2}}"#
        guard case .activity(let sessions, let agents)? = CoreEvent.decode(Data(line.utf8)) else {
            Issue.record("not an activity")
            return
        }
        #expect(agents == ["claude": 2] && sessions.first?.outputPrice == 20)
    }

    @Test func decodesEveryEventType() throws {
        let fixture = try Data(contentsOf: SnapshotTests.fixture)
        let compact = try JSONSerialization.data(withJSONObject: JSONSerialization.jsonObject(with: fixture))
        guard case .snapshot(let s)? = CoreEvent.decode(compact) else { Issue.record("snapshot"); return }
        #expect(s.periods["today"]?.cost == 42.5)

        // Go writes nanosecond fractions.
        let activity = Data("""
            {"type":"activity","sessions":[{"provider":"claude","project":"Demo","state":"working",\
            "started_at":"2026-12-03T10:04:12.123456789+03:00","last_event_at":"2026-12-03T10:15:02+03:00"}]}
            """.utf8)
        guard case .activity(let sessions, _)? = CoreEvent.decode(activity) else { Issue.record("activity"); return }
        #expect(sessions.count == 1 && sessions[0].isWorking && sessions[0].project == "Demo")
        #expect(sessions[0].branch == nil && sessions[0].client == nil)

        let described = Data("""
            {"type":"activity","sessions":[{"provider":"claude","project":"Demo","state":"idle",\
            "started_at":"2026-12-03T10:04:12+03:00","last_event_at":"2026-12-03T10:15:02+03:00",\
            "branch":"main","client":"claude-vscode"}]}
            """.utf8)
        guard case .activity(let withMeta, _)? = CoreEvent.decode(described) else { Issue.record("branch"); return }
        #expect(withMeta.first?.branch == "main" && withMeta.first?.client == "claude-vscode")
        #expect(withMeta.first?.isWorking == false)

        let done = Data(#"{"type":"done","provider":"codex","project":"X","duration_s":690}"#.utf8)
        #expect(CoreEvent.decode(done) == .done(TurnDone(provider: "codex", project: "X", durationS: 690)))

        let problem = Data(#"{"type":"error","source":"antigravity","message":"boom"}"#.utf8)
        #expect(CoreEvent.decode(problem) == .problem(CoreProblem(source: "antigravity", message: "boom")))

        #expect(CoreEvent.decode(Data(#"{"type":"future"}"#.utf8)) == nil)
        #expect(CoreEvent.decode(Data("not json".utf8)) == nil)
    }

    @Test func emptyActivityMeansNothingRuns() {
        guard case .activity(let s, _)? = CoreEvent.decode(Data(#"{"type":"activity","sessions":[]}"#.utf8)) else {
            Issue.record("activity"); return
        }
        #expect(s.isEmpty)
    }
}

struct ChartTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()

    func date(_ s: String) -> Date {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)!
    }

    func day(_ d: String, _ cost: Double) -> Snapshot.Day {
        Snapshot.Day(date: d, activeS: nil, providers: ["claude": .init(cost: cost, tokens: 10, activeS: 60)])
    }

    @Test func weekStartsMondayAndFillsGaps() {
        // 2026-12-03 is a Thursday.
        let bars = ChartSeries.bars(for: "week", daily: [day("2026-12-01", 5)], now: date("2026-12-03 12:00"), calendar: calendar)
        #expect(bars.map(\.id) == ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03"])
        #expect(bars[1].cost == 5 && bars[0].cost == 0)
    }

    @Test func todayShowsTwoWeeksAndMonthStartsOnFirst() {
        let now = date("2026-12-03 12:00")
        #expect(ChartSeries.bars(for: "today", daily: [], now: now, calendar: calendar).count == 14)
        #expect(ChartSeries.bars(for: "month", daily: [], now: now, calendar: calendar).count == 3)
    }

    @Test func yearAndAllAreMonthly() {
        let daily = [day("2025-11-20", 1), day("2026-02-02", 2), day("2026-02-10", 3)]
        let now = date("2026-12-03 12:00")
        let year = ChartSeries.bars(for: "year", daily: daily, now: now, calendar: calendar)
        #expect(year.count == 12 && year[1].cost == 5)
        let all = ChartSeries.bars(for: "all", daily: daily, now: now, calendar: calendar)
        #expect(all.first?.id == "2025-11" && all.count == 14)
    }

    @Test func subscriptionIsProratedByDays() {
        let now = date("2026-12-03 12:00")
        let fee = SubscriptionValue.fee(monthly: 30.44, period: "month", start: "2026-12-01", now: now, calendar: calendar)
        #expect(abs(fee - 3) < 0.0001)
        let allFee = SubscriptionValue.fee(monthly: 30.44, start: nil, fallbackStart: "2026-11-01", now: now, calendar: calendar)
        #expect(abs(allFee - 33) < 0.0001)
        #expect(SubscriptionValue.multiple(apiCost: 30, paid: fee).map { abs($0 - 10) < 0.001 } == true)
        #expect(SubscriptionValue.multiple(apiCost: 30, paid: 0) == nil)
    }
}

struct FormatTests {
    let en = Locale(identifier: "en_US")

    @Test func formats() {
        #expect(Format.money(1523.04, locale: en) == "$1,523")
        #expect(Format.money(12.4, locale: en) == "$12.40")
        #expect(Format.tokens(3_900_000_000, locale: en) == "3.9B")
        #expect(Format.tokens(245_000_000, locale: en) == "245M")
        #expect(Format.tokens(950, locale: en) == "950")
        #expect(Format.duration(220_800) == "61h 20m")
        #expect(Format.duration(720) == "12m")
        #expect(Format.multiple(6.94, locale: en) == "6.9×")
    }
}

struct CurrencyTests {
    let en = Locale(identifier: "en_US")
    let fx = Snapshot.ExchangeRates(date: "2026-12-03", rates: ["EUR": 0.92362, "TRY": 50.883])

    @Test func convertsWithDownloadedRate() {
        let tr = CurrencyDisplay.resolve(code: "TRY", manual: nil, fx: fx)
        #expect(Format.money(7.49, in: tr, locale: en) == "₺381.11")
        #expect(Format.money(100, in: tr, locale: en) == "₺5,088")
    }

    @Test func manualRateWinsAndMissingRateStaysUSD() {
        #expect(CurrencyDisplay.resolve(code: "EUR", manual: 0.9, fx: fx).rate == 0.9)
        #expect(CurrencyDisplay.resolve(code: "EUR", manual: nil, fx: nil) == .usd)
        #expect(CurrencyDisplay.resolve(code: "USD", manual: 3, fx: fx) == .usd)
    }
}

struct QuotaEventTests {
    @Test func decodesQuota() throws {
        let line = """
            {"type":"quota","fetched_at":"2026-12-03T15:00:00Z","providers":[\
            {"id":"claude","state":"ok","plan":"max","windows":[\
            {"id":"session","label":"5-hour session","used_percent":12.5,"resets_at":"2026-12-03T21:10:00.104853Z"},\
            {"id":"weekly","label":"Week, all models","used_percent":86.9,"resets_at":null}]},\
            {"id":"codex","state":"missing","windows":[]}]}
            """
        guard case .quota(let q)? = CoreEvent.decode(Data(line.utf8)) else {
            Issue.record("not decoded")
            return
        }
        #expect(q.providers.count == 2 && q.providers[0].windows[0].usedPercent == 12.5)
        #expect(q.providers[0].windows[0].resetsAt != nil && q.providers[0].windows[1].resetsAt == nil)
    }

    @Test func decodesQuotaWithNullWindows() {
        let line = """
            {"type":"quota","fetched_at":"2026-12-03T15:00:00Z","providers":[\
            {"id":"claude","state":"ok","plan":"max","windows":[]},\
            {"id":"codex","state":"missing","windows":null}]}
            """
        guard case .quota(let q)? = CoreEvent.decode(Data(line.utf8)) else {
            Issue.record("null windows quota not decoded")
            return
        }
        #expect(q.providers.count == 2 && q.providers[1].windows.isEmpty)
    }
}
