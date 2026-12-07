import Foundation
import Observation
import UsageCore
import UsageUI
import UserNotifications

/// Posts a notification when today's or this month's estimated spend first passes 80 % and 100 %
/// of the limit set in Settings. Each alert fires once per day or month.
@MainActor
final class BudgetWatcher {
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
        let daily = prefs.dailyBudget
        let monthly = prefs.monthlyBudget
        guard daily > 0 || monthly > 0, let snapshot = store.snapshot, snapshot.scan.state == "ready" else { return }
        let currency = prefs.display(fx: snapshot.fx)
        if daily > 0, let today = snapshot.periods["today"] {
            alert(spent: today.cost, limit: daily, period: "day", start: today.start, currency: currency)
        }
        if monthly > 0, let month = snapshot.periods["month"] {
            alert(spent: month.cost, limit: monthly, period: "month", start: month.start, currency: currency)
        }
    }

    private func alert(spent: Double, limit: Double, period: String, start: String?, currency: CurrencyDisplay) {
        let level = spent >= limit ? 100 : spent >= limit * 0.8 ? 80 : 0
        guard level > 0, let start else { return }
        // "2026-12-03#080" sorts before "2026-12-03#100" and before any later day.
        let key = "budgetAlert.\(period)"
        let stamp = start + "#" + String(format: "%03d", level)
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
                try await self.post(level: level, spent: spent, limit: limit, daily: period == "day", currency: currency)
                self.defaults.set(stamp, forKey: key)
            } catch {}
        }
    }

    private func post(level: Int, spent: Double, limit: Double, daily: Bool, currency: CurrencyDisplay) async throws {
        let content = UNMutableNotificationContent()
        let amounts = "~\(Format.money(spent, in: currency)) / \(Format.money(limit, in: currency))"
        content.title = switch (daily, level) {
        case (true, 100): String(localized: "Daily budget reached")
        case (true, _): String(localized: "Close to today's budget")
        case (false, 100): String(localized: "Monthly budget reached")
        default: String(localized: "Close to this month's budget")
        }
        content.body = String(localized: "\(amounts) at API list prices")
        let request = UNNotificationRequest(identifier: "budget.\(daily ? "day" : "month").\(level)", content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }
}
