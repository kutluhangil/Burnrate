import Foundation
import UsageCore

/// The arcade line over the stage and the badges under the panel, worked out from the logs alone:
/// nothing extra is stored, so a badge is always backed by the days on disk.
struct Score: Equatable {
    struct Badge: Equatable, Identifiable, Sendable {
        let id: String
        let art: PixelArt
        let earned: Bool
    }

    /// Grows with the square root of all tokens: level 1 from the first million, 10 at 100 million.
    let level: Int
    /// Days in a row with usage, up to today; a day still without any does not break it.
    let streak: Int
    /// The day with the most of the measure.
    let best: Double
    let badges: [Badge]

    init(snapshot: Snapshot?, measure: Measure, at date: Date, calendar: Calendar = .current) {
        let daily = (snapshot?.daily ?? []).filter { $0.providers.values.contains { $0.tokens > 0 } }
        let total = Double(snapshot?.periods["all"]?.tokens.total ?? 0)
        level = Int((total / 1e6).squareRoot())
        func worth(_ e: Snapshot.DayEntry) -> Double { measure == .cost ? e.cost : Double(e.tokens) }
        best = daily.map { $0.providers.values.reduce(0) { $0 + worth($1) } }.max() ?? 0

        let used = Set(daily.map(\.date))
        func isUsed(_ back: Int) -> Bool {
            calendar.date(byAdding: .day, value: -back, to: date).map { used.contains(LiteBoard.key($0, calendar)) } ?? false
        }
        var run = 0, back = isUsed(0) ? 0 : 1
        while isUsed(back) { run += 1; back += 1 }
        streak = run

        let longest = max(run, Self.longestRun(daily.map(\.date)))
        let mostTools = daily.map { $0.providers.values.count { $0.tokens > 0 } }.max() ?? 0
        let longestDay = daily.compactMap(\.activeS).max() ?? 0
        let earned: [String: Bool] = [
            "first": !daily.isEmpty, "week": longest >= 7, "month": longest >= 30, "hundred": daily.count >= 100,
            "trio": mostTools >= 3, "marathon": longestDay >= 8 * 3600, "tokens100m": total >= 1e8, "tokens1b": total >= 1e9,
        ]
        badges = Self.arts.map { Badge(id: $0.id, art: $0.art, earned: earned[$0.id] ?? false) }
    }

    /// The most days in a row among sorted day keys.
    static func longestRun(_ keys: [String]) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        var longest = 0, run = 0
        var previous: Date?
        for key in keys {
            let parts = key.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3,
                  let day = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { continue }
            run = previous.map { day.timeIntervalSince($0) == 86400 } == true ? run + 1 : 1
            longest = max(longest, run)
            previous = day
        }
        return longest
    }

    static func title(_ badge: String) -> String {
        switch badge {
        case "week": L("7 days in a row")
        case "month": L("30 days in a row")
        case "hundred": L("100 days of use")
        case "trio": L("Three tools in one day")
        case "marathon": L("8 active hours in one day")
        case "tokens100m": L("100 million tokens")
        case "tokens1b": L("1 billion tokens")
        default: L("First day")
        }
    }

    private static let arts: [(id: String, art: PixelArt)] = [
        ("first", PixelArt(rows: ["GRR....", "GRRRR..", "GRRRRRR", "GRRRR..", "GRR....", "G......", "G......"])),
        ("week", PixelArt(rows: ["...R...", "..RR.R.", ".RRRRR.", ".ROORR.", "ROYYORR", "ROYYOR.", ".RYYR.."])),
        ("month", PixelArt(rows: [".......", "Y..Y..Y", "YY.Y.YY", "YYYYYYY", "YRYPYRY", "YYYYYYY", "......."])),
        ("hundred", PixelArt(rows: ["GGGGGGG", "GRRRRRG", "GWWWWWG", "GWKWKWG", "GWWWWWG", "GWKWKWG", "GGGGGGG"])),
        ("trio", PixelArt(rows: ["..OOO..", "..OOO..", "..OOO..", "PPP.MMM", "PPP.MMM", "PPP.MMM", "......."])),
        ("marathon", PixelArt(rows: ["GGGGGGG", ".WYYYW.", "..WYW..", "...Y...", "..WYW..", ".WYYYW.", "GGGGGGG"])),
        ("tokens100m", PixelArt(rows: ["..YYY..", ".YYWYY.", "YYWYYYY", "YYWYYYY", "YYWYYYY", ".YYWYY.", "..YYY.."])),
        ("tokens1b", PixelArt(rows: [".......", ".CWWCC.", "CWCCCCC", "CCCCCCC", ".CCCCC.", "..CCC..", "...C..."])),
    ]
}
