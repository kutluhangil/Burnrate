import Foundation

/// One point of the 7-day system history: kept every 5 minutes from whatever sample is newest.
public struct HistoryPoint: Codable, Sendable, Equatable {
    public var at: Date
    public var cpu: Double?
    public var memory: Double?
    /// The CPU sensors' average, °C.
    public var cpuCelsius: Double?
    public var diskFreeBytes: UInt64?

    public init(at: Date, cpu: Double?, memory: Double?, cpuCelsius: Double?, diskFreeBytes: UInt64?) {
        self.at = at
        self.cpu = cpu
        self.memory = memory
        self.cpuCelsius = cpuCelsius
        self.diskFreeBytes = diskFreeBytes
    }

    public init(_ snapshot: MacSnapshot) {
        self.init(at: snapshot.takenAt, cpu: snapshot.cpu?.usage, memory: snapshot.memory?.usedPercent,
                  cpuCelsius: snapshot.thermal.cpu?.average,
                  diskFreeBytes: snapshot.volumes.first(where: \.startup)?.availableBytes)
    }
}

/// The last 7 days of `HistoryPoint`s, one per 5 minutes at most, saved as JSON after each new point.
public struct SystemHistory: Sendable, Equatable {
    public static let spacing: TimeInterval = 5 * 60
    public static let keep: TimeInterval = 7 * 24 * 3600

    public private(set) var points: [HistoryPoint] = []

    public init(points: [HistoryPoint] = []) {
        self.points = points.sorted { $0.at < $1.at }
    }

    /// Adds a point when the last one is at least 5 minutes old; drops points older than 7 days.
    /// Returns whether anything changed.
    @discardableResult
    public mutating func add(_ point: HistoryPoint) -> Bool {
        // 10 % slack: the history timer may fire a little early.
        if let last = points.last, point.at.timeIntervalSince(last.at) < Self.spacing * 0.9 { return false }
        points.append(point)
        let cutoff = point.at.addingTimeInterval(-Self.keep)
        if let first = points.firstIndex(where: { $0.at >= cutoff }), first > 0 { points.removeFirst(first) }
        return true
    }

    public static func load(from url: URL) -> SystemHistory {
        guard let data = try? Data(contentsOf: url),
              let points = try? decoder.decode([HistoryPoint].self, from: data) else { return SystemHistory() }
        return SystemHistory(points: points)
    }

    public func save(to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? Self.encoder.encode(points) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    /// `~/Library/Application Support/Burnrate/system-history.json`.
    public static var defaultFile: URL {
        URL.applicationSupportDirectory.appending(path: "Burnrate/system-history.json")
    }
}
