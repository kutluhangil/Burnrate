import LiteUI
import Observation
import UserNotifications

/// Posts a notification when a limit is 90 % used, while the user wants that. The system asks for
/// permission when the option is turned on, not before.
@MainActor
final class LimitNotifier: NSObject, UNUserNotificationCenterDelegate {
    private let store: LiteStore
    private let prefs: LitePreferences
    private let openPanel: () -> Void
    private let center = UNUserNotificationCenter.current()
    private var isOn = false

    init(store: LiteStore, prefs: LitePreferences, openPanel: @escaping () -> Void) {
        self.store = store
        self.prefs = prefs
        self.openPanel = openPanel
        super.init()
        center.delegate = self
        observe()
    }

    private func observe() {
        withObservationTracking {
            if prefs.warnLimits != isOn {
                isOn = prefs.warnLimits
                if isOn { ask() }
            }
            // Taken only while they can be shown: one missed while the option was off comes later.
            if isOn, store.snapshot != nil { store.takeWarnings().forEach(post) }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func ask() {
        Task {
            let isGranted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            prefs.areNoticesRefused = !isGranted
            if !isGranted { prefs.warnLimits = false }
        }
    }

    private func post(_ warning: LimitWarning) {
        let content = UNMutableNotificationContent()
        content.title = warning.title
        content.body = warning.body
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "limit.\(warning.id)", content: content, trigger: nil))
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter,
                                            willPresent _: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_: UNUserNotificationCenter, didReceive _: UNNotificationResponse) async {
        await MainActor.run { openPanel() }
    }
}
