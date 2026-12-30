import Foundation
import UsageCore

/// A limit that is all but used up, worth a notification.
public struct LimitWarning: Equatable, Sendable {
    static let level = 90.0

    /// The tool and its window.
    public let id: String
    /// The window's run, named by its reset; a warning is given once in it.
    let run: String
    public let title: String
    public let body: String

    /// The windows over 90 %, by what the tools themselves recorded: an estimate can be wrong and an
    /// old reading says nothing about now.
    static func due(in snapshot: Snapshot, at now: Date, locale: Locale = .current) -> [LimitWarning] {
        LimitBoard.cards(limits: snapshot.measuredLimits, quota: nil).filter {
            $0.isReading && $0.usedPercent >= level && ($0.resetsAt.map { $0 > now } ?? true)
        }.map { LimitWarning($0, at: now, locale: locale) }
    }

    private init(_ card: LimitCard, at now: Date, locale: Locale) {
        id = card.id
        // Readings of the same reset differ by seconds.
        run = card.resetsAt.map { "r\(Int(($0.timeIntervalSince1970 / 600).rounded()))" } ?? "d" + LiteBoard.key(now, .current)
        let name = "\(LiteTools.shortName(card.provider)): \(Self.window(card))"
        let percent = Int(card.usedPercent.rounded(.down)), reset = card.resetsAt.map { Self.reset($0, now, locale) }
        if percent >= 100 {
            title = L("\(name) is used up")
            body = reset ?? ""
        } else if let end = card.pace?.exhaustsAt, end > now, end < card.resetsAt ?? .distantFuture {
            title = L("\(name) runs out in \(Self.duration(end.timeIntervalSince(now)))")
            body = [L("\(String(percent))% is used."), reset].compactMap(\.self).joined(separator: " ")
        } else {
            title = L("\(name) is at \(String(percent))%")
            body = reset ?? ""
        }
    }

    private static func window(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("5-hour limit")
        case "weekly": L("7-day limit")
        case "monthly": L("monthly limit")
        default: L("\(card.label) limit")
        }
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        Format.duration(Int64(max(seconds, 60)), hour: L("h"), minute: L("m"))
    }

    private static func reset(_ date: Date, _ now: Date, _ locale: Locale) -> String {
        let left = date.timeIntervalSince(now)
        if left < 86400 { return L("It starts over in \(duration(left)).") }
        return L("It starts over on \(date.formatted(.dateTime.weekday(.wide).hour().minute().locale(locale))).")
    }
}

/// Remembers the warnings given, across launches too.
struct WarningLog {
    private static let key = "limitWarnings"
    private let defaults: UserDefaults?
    private var given: [String: String]

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        given = defaults?.dictionary(forKey: Self.key) as? [String: String] ?? [:]
    }

    /// The warnings not given yet in their window's run; they count as given from now on.
    mutating func take(_ due: [LimitWarning]) -> [LimitWarning] {
        let new = due.filter { given[$0.id] != $0.run }
        guard !new.isEmpty else { return [] }
        for warning in new { given[warning.id] = warning.run }
        defaults?.set(given, forKey: Self.key)
        return new
    }
}
