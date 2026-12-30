import Foundation
import UsageCore

/// Made-up usage that ends now, so the app can be seen without any of the tools installed. It is
/// built as the core's own JSON and goes through the same decoder.
public enum SampleData {
    /// `thisHour` is what the running hour has cost so far, in dollars.
    public static func events(at now: Date = .now, thisHour: Double = 3.4, calendar: Calendar = .current) -> [CoreEvent] {
        let sessions = [
            LiveSession(provider: "claude", project: "atlas-web", state: "working", startedAt: now.addingTimeInterval(-540),
                        lastEventAt: now, client: "cli", outputPrice: 20),
            LiveSession(provider: "codex", project: "atlas-api", state: "working", startedAt: now.addingTimeInterval(-1260),
                        lastEventAt: now.addingTimeInterval(-4), client: "cli"),
            LiveSession(provider: "antigravity", project: "field-notes", state: "waiting", startedAt: now.addingTimeInterval(-4000),
                        lastEventAt: now.addingTimeInterval(-1500)),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: snapshot(now, thisHour, calendar)),
              let event = CoreEvent.decode(data) else { return [] }
        return [event, .activity(sessions, agents: ["claude": 1])]
    }

    private static let tools = ["claude", "codex", "antigravity"]
    /// Dollars by day back from today, one column a tool.
    private static let week: [[Double]] = [
        [31.4, 8.2, 4.1], [14.6, 22.8, 0], [41.9, 6.3, 7.7], [8.1, 0, 12.2], [4.6, 0, 0], [19.8, 27.5, 5.4], [18.3, 9.1, 0],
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
        let daily: [[String: Any]] = (0..<126).reversed().map { back in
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
        let sums = tools.indices.map { tool in week.reduce(0) { $0 + $1[tool] } }
        let windows: [[String: Any]] = [
            ["id": "session", "label": "5 hours", "minutes": 300, "used_percent": 18, "resets_at": stamp(now.addingTimeInterval(7980)),
             "confidence": "measured"],
            ["id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 46,
             "resets_at": stamp(now.addingTimeInterval(2.5 * 86400)), "confidence": "measured"],
        ]
        let estimate: [[String: Any]] = [
            ["id": "session", "label": "5 hours", "minutes": 300, "used_percent": 61, "confidence": "derived"],
            ["id": "weekly", "label": "7 days", "minutes": 10080, "used_percent": 74, "confidence": "derived"],
        ]
        return [
            "type": "snapshot", "v": Snapshot.version, "generated_at": stamp(now), "currency": "USD",
            "scan": ["state": "ready", "progress": 1],
            "periods": ["today": period(week[0], 1, 4), "week": period(sums, 1, 21), "month": period(sums, 3.6, 84),
                        "year": period(sums, 17, 510), "all": period(sums, 18, 602)],
            "daily": daily,
            "hourly": ["typical_cost": 4.9, "typical_tokens": Int(4.9 * tokensPerDollar), "hours": hourly],
            "coverage": ["unpriced_models": [], "sources": [:]] as [String: Any],
            "fx": ["date": LiteBoard.key(now, calendar), "rates": ["EUR": 0.92, "TRY": 50.9]] as [String: Any],
            "limits": [["id": "codex", "source": "logs", "observed_at": stamp(now), "windows": windows],
                       ["id": "claude", "source": "plan", "plan": "max-5x", "observed_at": stamp(now),
                        "windows": estimate]] as [[String: Any]],
        ]
    }

    private static func entry(_ usd: Double) -> [String: Any] {
        ["cost": usd, "tokens": Int(usd * tokensPerDollar), "active_s": Int(usd * secondsPerDollar)]
    }

    /// A period of `times` the dollars of each tool.
    private static func period(_ dollars: [Double], _ times: Double, _ sessions: Int) -> [String: Any] {
        let usd = dollars.reduce(0, +)
        let byTool: [[String: Any]] = zip(tools, dollars).filter { $0.1 > 0 }.map { id, own in
            totals(own * times, sessions / tools.count).merging(["id": id, "share": own / usd]) { $1 }
        }
        return totals(usd * times, sessions).merging(["by_provider": byTool]) { $1 }
    }

    private static func totals(_ usd: Double, _ sessions: Int) -> [String: Any] {
        let total = Int(usd * tokensPerDollar), output = total / 90, written = total / 40, input = total / 300
        return ["cost": usd, "unpriced_tokens": 0, "active_s": Int(usd * secondsPerDollar), "sessions": sessions,
                "tokens": ["input": input, "output": output, "cache_write": written, "cache_read": total - input - output - written,
                           "reasoning": 0, "total": total]]
    }
}
