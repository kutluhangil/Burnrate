import Foundation
import Observation
import UsageCore
import UsageUI
import UserNotifications

/// Posts a notification when a limit window read on this Mac or over the network first passes
/// 80 % and when it fills up. Each alert fires once per window run (until its reset), or once a day
/// for a window with no reset time. Estimates and old readings never alert.
@MainActor
final class LimitWatcher {
    private let store: UsageStore
    private let prefs: Preferences
    private let defaults: UserDefaults
    private var inFlight: Set<String> = []

    init(store: UsageStore, prefs: Preferences, defaults: UserDefaults = .standard) {
        self.store = store
        self.prefs = prefs
        self.defaults = defaults
        observe()
    }

    private func observe() {
        withObservationTracking {
            check()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func check() {
        guard prefs.limitAlerts else { return }
        for card in store.limitCards(network: prefs.showQuotas) where card.isReading {
            alert(card)
        }
    }

    private func alert(_ card: LimitCard) {
        let level = card.usedPercent >= 100 ? 100 : card.usedPercent >= 80 ? 80 : 0
        guard level > 0 else { return }
        let key = "limitAlert.\(card.id)"
        let stamp = Self.run(of: card) + "#" + String(format: "%03d", level)
        if let last = defaults.string(forKey: key), last >= stamp { return }
        guard !inFlight.contains(key) else { return }
        inFlight.insert(key)
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.inFlight.remove(key) }
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            guard granted else { return }
            if let last = self.defaults.string(forKey: key), last >= stamp { return }
            do {
                try await Self.post(card, level: level)
                self.defaults.set(stamp, forKey: key)
            } catch {}
        }
    }

    /// Names the window's current run: its reset to ten minutes (readings jitter by seconds), or
    /// the day when the tool gives no reset.
    static func run(of card: LimitCard) -> String {
        if let reset = card.resetsAt {
            return String(format: "r%012d", Int(reset.timeIntervalSince1970 / 600))
        }
        return "d" + Date().formatted(.iso8601.year().month().day())
    }

    private static func post(_ card: LimitCard, level: Int) async throws {
        let name = "\(Theme.providerName(card.provider)) \(LimitText.windowName(card))"
        let percent = Int(card.usedPercent.rounded())
        let content = UNMutableNotificationContent()
        content.title = level == 100
            ? String(localized: "\(name) limit reached")
            : String(localized: "\(name) limit at \(percent)%")
        if let reset = card.resetsAt {
            content.body = String(localized: "Starts over \(reset.formatted(.dateTime.weekday(.abbreviated).hour().minute())).")
        }
        let request = UNNotificationRequest(identifier: "limit.\(card.id).\(level)", content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }
}
