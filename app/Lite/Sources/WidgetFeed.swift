import Foundation
import LiteUI
import Observation
import Security
import WidgetKit

/// Leaves the score and the limits for the widget: news within a minute, small changes every fifteen,
/// so that the system's daily allowance of refreshes lasts.
@MainActor
final class WidgetFeed {
    private static let newsGap = 60.0
    private static let usualGap = 900.0

    private let store: LiteStore
    private let prefs: LitePreferences
    private var sent: WidgetNote?
    private var next: Task<Void, Never>?

    init(store: LiteStore, prefs: LitePreferences) {
        self.store = store
        self.prefs = prefs
        // Only the team's own builds may use the folder; in another one the system would ask the user.
        if Self.isTeamBuild { observe() }
    }

    private func observe() {
        withObservationTracking {
            consider()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func consider() {
        guard let brief = WidgetBrief(store: store, prefs: prefs), brief != sent?.brief else { return }
        next?.cancel()
        let gap = brief.isNews(since: sent?.brief) ? Self.newsGap : Self.usualGap
        let wait = sent.map { gap - Date.now.timeIntervalSince($0.at) } ?? 0
        guard wait > 0 else { return send(brief) }
        next = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { self?.consider() }
        }
    }

    private func send(_ brief: WidgetBrief) {
        let note = WidgetNote(at: .now, brief: brief)
        guard (try? note.write()) != nil else { return }
        sent = note
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetBrief.kind)
    }

    private static var isTeamBuild: Bool {
        var code: SecCode?, file: SecStaticCode?, info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess
        else { return false }
        let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
        return team.map(WidgetBrief.group.hasPrefix) ?? false
    }
}
