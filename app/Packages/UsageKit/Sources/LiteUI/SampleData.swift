import Foundation
import UsageCore

/// Made-up usage that ends now, so the app can be seen without any of the tools installed. It is
/// built as the core's own JSON and goes through the same decoder.
public enum SampleData {
    /// `thisHour` is what the running hour has cost so far, in dollars.
    public static func events(at now: Date = .now, thisHour: Double = 3.4, calendar: Calendar = .current) -> [CoreEvent] {
        let session = LiveSession(provider: "claude", project: "atlas-web", state: "working",
                                  startedAt: now.addingTimeInterval(-540), lastEventAt: now)
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot(now, thisHour, calendar)),
              let event = CoreEvent.decode(data) else { return [] }
        return [event, .activity([session])]
    }

    private static let tools = ["claude", "codex", "antigravity"]
    /// Dollars by day back from today, one column a tool.
    private static let week: [[Double]] = [
        [31.4, 8.2, 4.1], [22.8, 14.6, 0], [41.9, 6.3, 7.7], [12.1, 0, 3.2], [4.6, 0, 0], [27.5, 19.8, 5.4], [18.3, 9.1, 0],
    ]
    /// Dollars by clock hour back from the one before this.
    private static let hours: [Double] = [
        9.4, 2.2, 0, 5.1, 12.6, 3.3, 1.2, 0, 0, 0, 0,
        0, 0, 0, 0, 2.8, 4.9, 7.2, 3.1, 0, 5.5, 8.1, 2.4,
    ]
    private static let tokensPerDollar = 1_480_000.0
    private static let secondsPerDollar = 210.0

    private static func snapshot(_ now: Date, _ thisHour: Double, _ calendar: Calendar) -> [String: Any] {
        let stamp = { (date: Date) in date.formatted(.iso8601) }
        let daily: [[String: Any]] = (0..<35).reversed().map { back in
            let spent = week[back % 7]
            let day = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            let entries = Dictionary(uniqueKeysWithValues: zip(tools, spent).filter { $0.1 > 0 }.map { ($0, entry($1)) })
            let active = Int(spent.reduce(0, +) * secondsPerDollar)
            return ["date": LiteBoard.key(day, calendar), "active_s": active, "providers": entries]
        }
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let hourly: [[String: Any]] = ([thisHour] + hours).enumerated().reversed().filter { $0.element > 0 }.map { back, usd in
            ["start": stamp(hour.addingTimeInterval(-Double(back) * 3600)), "cost": usd, "unpriced_tokens": 0,
             "tokens": Int(usd * tokensPerDollar)]
        }
        let days = week.map { $0.reduce(0, +) }
        let total = days.reduce(0, +)
        let reset = stamp(now.addingTimeInterval(2.5 * 86400))
        return [
            "type": "snapshot", "v": Snapshot.version, "generated_at": stamp(now), "currency": "USD",
            "scan": ["state": "ready", "progress": 1],
            "periods": ["today": period(days[0], 4), "week": period(total, 21), "month": period(total * 3.6, 84),
                        "year": period(total * 21, 510), "all": period(total * 24, 602)],
            "daily": daily,
            "hourly": ["typical_cost": 4.9, "typical_tokens": Int(4.9 * tokensPerDollar), "hours": hourly],
            "coverage": ["unpriced_models": [], "sources": [:]] as [String: Any],
            "fx": ["date": LiteBoard.key(now, calendar), "rates": ["EUR": 0.92, "TRY": 50.9]] as [String: Any],
            "limits": [["id": "codex", "source": "logs", "observed_at": stamp(now), "windows": [
                ["id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 46, "resets_at": reset,
                 "confidence": "measured"] as [String: Any],
            ]] as [String: Any]],
        ]
    }

    private static func entry(_ usd: Double) -> [String: Any] {
        ["cost": usd, "tokens": Int(usd * tokensPerDollar), "active_s": Int(usd * secondsPerDollar)]
    }

    private static func period(_ usd: Double, _ sessions: Int) -> [String: Any] {
        let total = Int(usd * tokensPerDollar), output = total / 90, written = total / 40, input = total / 300
        return ["cost": usd, "unpriced_tokens": 0, "active_s": Int(usd * secondsPerDollar), "sessions": sessions, "by_provider": [Any](),
                "tokens": ["input": input, "output": output, "cache_write": written, "cache_read": total - input - output - written,
                           "reasoning": 0, "total": total]]
    }
}
