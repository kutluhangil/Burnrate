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
    /// Subscription limits measured on this machine; empty from cores before 0.6.
    public var measuredLimits: [Limit] { limits ?? [] }

    /// One tool's limits, read from Claude Code's status line (Burnrate's hook) or the tool's logs.
    public struct Limit: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        /// statusline or logs.
        public let source: String
        public let plan: String?
        public let observedAt: Date
        public let windows: [LimitWindow]
    }

    /// One limit. `id` is session, weekly or monthly by length, m<minutes> for other lengths and
    /// model:<name> for a model that ran out (Antigravity).
    public struct LimitWindow: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
        public let minutes: Int?
        public let usedPercent: Double
        public let resetsAt: Date?
        /// measured, or stale once the window started over after the reading.
        public let confidence: String
        public var isStale: Bool { confidence == "stale" }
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
