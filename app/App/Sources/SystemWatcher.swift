import Foundation
import MacMonitor
import Observation
import UsageCore
import UsageUI
import UserNotifications

/// Keeps the 7-day history and the system alerts going with nothing on screen: the Mac every 5
/// minutes, Docker every 5 minutes, and a notification for each problem at most every 30 minutes.
@MainActor
final class SystemWatcher {
    private let prefs: Preferences
    private let mac: MacMonitor
    private let docker: DockerMonitor
    private let throttle = AlertThrottle()

    init(prefs: Preferences, mac: MacMonitor, docker: DockerMonitor) {
        self.prefs = prefs
        self.mac = mac
        self.docker = docker
        mac.onSample = { [weak self] snapshot in self?.check(SystemAlerts.mac(snapshot)) }
        docker.onReport = { [weak self] report in self?.check(SystemAlerts.docker(report)) }
        observe()
    }

    private func observe() {
        withObservationTracking {
            mac.recordsHistory = prefs.systemHistory
            mac.want(.history, prefs.systemAlerts || prefs.systemHistory)
            docker.want(.alerts, prefs.systemAlerts && prefs.showDocker)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func check(_ alerts: [SystemAlert]) {
        guard prefs.systemAlerts else { return }
        for alert in alerts where throttle.shouldFire(alert) {
            Task { await Self.post(alert) }
        }
    }

    private static func post(_ alert: SystemAlert) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        try? await center.add(UNNotificationRequest(identifier: "system.\(alert.id)", content: content, trigger: nil))
    }
}
