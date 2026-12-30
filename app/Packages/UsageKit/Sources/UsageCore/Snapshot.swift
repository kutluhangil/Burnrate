import Foundation

/// NDJSON contract with `burnrate-core` (docs/API.md). Change it together with
/// `core/internal/model`, `linux/burnrate/model.py` and `core/testdata/snapshot-v1.json`.
public struct Snapshot: Decodable, Sendable, Equatable {
    public static let version = 1
    public static let periodIDs = ["today", "week", "month", "year", "all"]
    /// The rolling last 30 days, shown in the picker when turned on in Settings.
    public static let last30 = "last30"

    public let v: Int
    public let generatedAt: Date
    public let currency: String
    public let scan: Scan
    public let periods: [String: Period]
    public let daily: [Day]
    public let coverage: Coverage
    /// Units of each currency per US dollar; nil until rates were ever downloaded.
    public let fx: ExchangeRates?
    let limits: [Limit]?
    let burst: Burst?
    let recentSessions: [RecentSession]?
    let quotaSpend: [QuotaSpend]?
    /// The last 24 clock hours beside the user's usual hour; nil without recent usage or before 0.7.
    public let hourly: Hourly?
    /// Subscription limits measured on this machine, then plan estimates; empty from cores before 0.6.
    public var measuredLimits: [Limit] { limits ?? [] }
    /// The last hour of one tool's sub-agent work, when it is far past this user's usual agent hour.
    public var agentBurst: Burst? { burst }
    /// The most recently active sessions, newest first; empty from cores before 0.6.
    public var recent: [RecentSession] { recentSessions ?? [] }
    /// What the network quota's windows spent, by "provider/window"; empty until a quota round ran.
    public var spendOfQuotaWindows: [String: [WindowSpend]] {
        Dictionary((quotaSpend ?? []).map { ("\($0.provider)/\($0.window)", $0.spend) }, uniquingKeysWith: { a, _ in a })
    }

    public struct QuotaSpend: Decodable, Sendable, Equatable {
        public let provider: String
        public let window: String
        public let spend: [WindowSpend]
    }

    /// One tool's limits, read from Claude Code's status line (Burnrate's hook) or the tool's logs,
    /// or estimated from the plan the user picked (source "plan"). A tool can have both, so list
    /// them by `key` (provider and source), not by `id`.
    public struct Limit: Decodable, Sendable, Equatable {
        /// The provider id.
        public let id: String
        /// statusline, cache, logs or plan.
        public let source: String
        public let plan: String?
        public let observedAt: Date
        public let windows: [LimitWindow]
        public var key: String { "\(id):\(source)" }
        public var isEstimate: Bool { source == "plan" }
    }

    /// One limit. `id` is session, weekly or monthly by length, m<minutes> for other lengths and
    /// model:<name> for a model that ran out (Antigravity).
    public struct LimitWindow: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
        public let minutes: Int?
        public let usedPercent: Double
        public let resetsAt: Date?
        /// measured; stale once the window started over after the reading; derived for a plan estimate.
        public let confidence: String
        /// Where the window is heading by its reset; nil when there is too little to project from.
        public let pace: Pace?
        let spend: [WindowSpend]?
        public var isStale: Bool { confidence == "stale" }
        /// What the logs here spent in the running window and the ones before it, newest first.
        public var spending: [WindowSpend] { spend ?? [] }
    }

    /// Usage priced at API rates between `start` and `end` (the reset; ahead for the running window).
    public struct WindowSpend: Decodable, Sendable, Equatable {
        public let start: Date
        public let end: Date
        public let cost: Double
        public let tokens: Int64
        public let unpricedTokens: Int64

        public init(start: Date, end: Date, cost: Double, tokens: Int64, unpricedTokens: Int64) {
            self.start = start
            self.end = end
            self.cost = cost
            self.tokens = tokens
            self.unpricedTokens = unpricedTokens
        }
    }

    /// A projection, never a reading. `risk` is healthy, at_risk or over.
    public struct Pace: Decodable, Sendable, Equatable {
        public let projectedPercent: Double
        public let risk: String
        public let exhaustsAt: Date?
    }

    public struct Burst: Decodable, Sendable, Equatable {
        public let provider: String
        public let since: Date
        public let tokens: Int64
        public let cost: Double
        public let unpricedTokens: Int64
        /// How many times this user's median agent hour.
        public let factor: Double
    }

    /// One recent session folded to a row; `model` is the one that used the most tokens.
    public struct RecentSession: Decodable, Sendable, Equatable, Identifiable {
        public let provider: String
        public let project: String?
        public let model: String?
        public let startedAt: Date
        public let lastAt: Date
        public let tokens: Int64
        public let cost: Double
        public let unpricedTokens: Int64
        public var id: String { "\(provider):\(startedAt.timeIntervalSince1970)" }
    }

    public struct Hourly: Decodable, Sendable, Equatable {
        /// Medians over every hour with usage in the kept 35 days.
        public let typicalCost: Double
        public let typicalTokens: Int64
        /// Oldest first; hours without usage are left out.
        public let hours: [Hour]
    }

    public struct Hour: Decodable, Sendable, Equatable {
        public let start: Date
        public let cost: Double
        public let unpricedTokens: Int64
        public let tokens: Int64
    }

    public struct ExchangeRates: Decodable, Sendable, Equatable {
        public let date: String
        public let rates: [String: Double]

        public init(date: String, rates: [String: Double]) {
            self.date = date
            self.rates = rates
        }
    }

    public struct Scan: Decodable, Sendable, Equatable {
        public let state: String
        public let progress: Double
    }

    public struct Period: Decodable, Sendable, Equatable {
        public let start: String?
        public let cost: Double
        public let unpricedTokens: Int64
        public let tokens: Tokens
        public let activeS: Int64
        public let sessions: Int
        public let byProvider: [ProviderTotal]
        let byProject: [ProjectTotal]?
        /// Month only: the cost carried to the month's end at the pace so far (nil early in the month).
        public let forecast: Double?
        /// Top projects by cost; empty from cores that do not report them.
        public var projects: [ProjectTotal] { byProject ?? [] }
    }

    public struct ProjectTotal: Decodable, Sendable, Equatable {
        public let name: String
        public let cost: Double
        public let unpricedTokens: Int64
        public let tokens: Int64
        public let providers: [String]
    }

    public struct Tokens: Decodable, Sendable, Equatable {
        public let input: Int64
        public let output: Int64
        public let cacheRead: Int64
        public let cacheWrite: Int64
        public let reasoning: Int64
        public let total: Int64
    }

    public struct ProviderTotal: Decodable, Sendable, Equatable {
        public let id: String
        public let cost: Double
        public let unpricedTokens: Int64
        public let tokens: Tokens
        public let activeS: Int64
        public let sessions: Int
        public let share: Double
        public let topModel: String?
    }

    public struct Day: Decodable, Sendable, Equatable {
        public let date: String
        /// The tools' overlapping minutes merged; absent from older cores.
        public let activeS: Int64?
        public let providers: [String: DayEntry]
    }

    public struct DayEntry: Decodable, Sendable, Equatable {
        public let cost: Double
        public let tokens: Int64
        public let activeS: Int64
    }

    public struct Coverage: Decodable, Sendable, Equatable {
        public let unpricedModels: [String]
        public let sources: [String: String]
        public let files: [String: Int]?
        public let skipped: [String: Int]?
    }

    /// Decoder matching the core's encoding: snake_case keys, RFC 3339 dates with fractions.
    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(text, strategy: .iso8601) { return date }
            if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(text)"))
        }
        return decoder
    }
}
