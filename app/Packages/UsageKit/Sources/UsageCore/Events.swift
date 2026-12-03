import Foundation

/// One live session from an `activity` event.
public struct LiveSession: Decodable, Sendable, Equatable, Identifiable {
    public let provider: String
    public let project: String
    public let state: String
    public let startedAt: Date
    public let lastEventAt: Date

    public var id: String { "\(provider)/\(project)/\(startedAt.timeIntervalSince1970)" }
    public var isWorking: Bool { state == "working" }

    public init(provider: String, project: String, state: String, startedAt: Date, lastEventAt: Date) {
        self.provider = provider
        self.project = project
        self.state = state
        self.startedAt = startedAt
        self.lastEventAt = lastEventAt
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

/// Everything `usageai-core watch` writes, one JSON object per line.
public enum CoreEvent: Sendable, Equatable {
    case snapshot(Snapshot)
    case activity([LiveSession])
    case done(TurnDone)
    case problem(CoreProblem)

    private struct Envelope: Decodable { let type: String }
    private struct ActivityBody: Decodable { let sessions: [LiveSession] }

    /// Decodes one line; unknown event types and malformed lines give nil.
    public static func decode(_ line: Data) -> CoreEvent? {
        let decoder = Snapshot.decoder()
        guard let kind = try? decoder.decode(Envelope.self, from: line).type else { return nil }
        switch kind {
        case "snapshot":
            guard let s = try? decoder.decode(Snapshot.self, from: line), s.v == Snapshot.version else { return nil }
            return .snapshot(s)
        case "activity":
            return (try? decoder.decode(ActivityBody.self, from: line)).map { .activity($0.sessions) }
        case "done":
            return (try? decoder.decode(TurnDone.self, from: line)).map { .done($0) }
        case "error":
            return (try? decoder.decode(CoreProblem.self, from: line)).map { .problem($0) }
        default:
            return nil
        }
    }
}
