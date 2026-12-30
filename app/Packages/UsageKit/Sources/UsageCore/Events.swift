import Foundation

/// One live session from an `activity` event.
public struct LiveSession: Decodable, Sendable, Equatable, Identifiable {
    public let provider: String
    public let project: String
    public let state: String
    public let startedAt: Date
    public let lastEventAt: Date
    /// Git branch, when the tool logs it.
    public let branch: String?
    /// How the tool was started (`cli`, `claude-vscode`…), when the tool logs it.
    public let client: String?
    /// List price of the model it runs, in USD per million output tokens, when known.
    public let outputPrice: Double?

    public var id: String { "\(provider)/\(project)/\(startedAt.timeIntervalSince1970)" }
    public var isWorking: Bool { state == "working" }

    /// "CLI", "VS Code"… from how the tool was started; nil when the log does not say.
    public var clientName: String? {
        guard let client = client?.lowercased(), !client.isEmpty else { return nil }
        if client == "cli" { return "CLI" }
        let known = [("vscode", "VS Code"), ("jetbrains", "JetBrains"), ("desktop", "Desktop"), ("sdk", "SDK"), ("web", "Web")]
        return known.first { client.contains($0.0) }?.1 ?? client.replacingOccurrences(of: "claude-", with: "").capitalized
    }

    public init(provider: String, project: String, state: String, startedAt: Date, lastEventAt: Date,
                branch: String? = nil, client: String? = nil, outputPrice: Double? = nil) {
        self.provider = provider
        self.project = project
        self.state = state
        self.startedAt = startedAt
        self.lastEventAt = lastEventAt
        self.branch = branch
        self.client = client
        self.outputPrice = outputPrice
    }
}

/// A finished turn.
public struct TurnDone: Decodable, Sendable, Equatable {
    public let provider: String
    public let project: String
    public let durationS: Int64

    public init(provider: String, project: String, durationS: Int64) {
        self.provider = provider
        self.project = project
        self.durationS = durationS
    }
}

/// A non-fatal problem reported by the core.
public struct CoreProblem: Decodable, Sendable, Equatable {
    public let source: String
    public let message: String

    public init(source: String, message: String) {
        self.source = source
        self.message = message
    }
}

/// Subscription limits from a `quota` event (only with quotas turned on).
public struct QuotaReport: Decodable, Sendable, Equatable {
    public let fetchedAt: Date
    public let providers: [Provider]

    public struct Provider: Decodable, Sendable, Equatable {
        public let id: String
        /// ok, missing, expired, limited or error.
        public let state: String
        public let error: String?
        public let plan: String?
        public let windows: [Window]

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: ProviderCodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            state = try container.decode(String.self, forKey: .state)
            error = try container.decodeIfPresent(String.self, forKey: .error)
            plan = try container.decodeIfPresent(String.self, forKey: .plan)
            windows = try container.decodeIfPresent([Window].self, forKey: .windows) ?? []
        }
    }

    public struct Window: Decodable, Sendable, Equatable {
        public let id: String
        public let label: String
        public let usedPercent: Double
        public let resetsAt: Date?
    }
}

private enum ProviderCodingKeys: String, CodingKey {
    case id, state, error, plan, windows
}

/// Everything `burnrate-core watch` writes, one JSON object per line.
public enum CoreEvent: Sendable, Equatable {
    case snapshot(Snapshot)
    /// The live sessions, and the sub-agents at work by provider.
    case activity([LiveSession], agents: [String: Int] = [:])
    case done(TurnDone)
    case problem(CoreProblem)
    case quota(QuotaReport)

    private struct Envelope: Decodable { let type: String }
    private struct ActivityBody: Decodable { let sessions: [LiveSession]; let agents: [String: Int]? }

    /// Decodes one line; unknown event types and malformed lines give nil.
    public static func decode(_ line: Data) -> CoreEvent? {
        let decoder = Snapshot.decoder()
        guard let kind = try? decoder.decode(Envelope.self, from: line).type else { return nil }
        switch kind {
        case "snapshot":
            guard let s = try? decoder.decode(Snapshot.self, from: line), s.v == Snapshot.version else { return nil }
            return .snapshot(s)
        case "activity":
            return (try? decoder.decode(ActivityBody.self, from: line)).map { .activity($0.sessions, agents: $0.agents ?? [:]) }
        case "done":
            return (try? decoder.decode(TurnDone.self, from: line)).map { .done($0) }
        case "quota":
            return (try? decoder.decode(QuotaReport.self, from: line)).map { .quota($0) }
        case "error":
            return (try? decoder.decode(CoreProblem.self, from: line)).map { .problem($0) }
        default:
            return nil
        }
    }
}
