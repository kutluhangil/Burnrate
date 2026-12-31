import Foundation

/// The language the user picked for this app alone, in the same setting as System Settings › Language & Region.
enum AppLanguage: String, CaseIterable, Sendable {
    case system, english = "en", turkish = "tr"

    private static let key = "AppleLanguages"
    /// What the running app was started with.
    static let atLaunch = chosen()

    /// `domain` is the app's own settings; the same key in the global ones is the Mac's language order.
    static func chosen(_ defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) -> AppLanguage {
        let own = domain.flatMap { defaults.persistentDomain(forName: $0)?[key] as? [String] }
        return own?.first.flatMap { AppLanguage(rawValue: String($0.prefix(2))) } ?? .system
    }

    func choose(_ defaults: UserDefaults = .standard) {
        if self == .system { defaults.removeObject(forKey: Self.key) } else { defaults.set([rawValue], forKey: Self.key) }
    }
}
