import Foundation

/// Carries the settings saved under the app's old name (UsageAI Bar) over to Burnrate, once.
public enum LegacyDefaults {
    public static let legacyDomain = "io.github.kutluhangil.UsageAIBar"
    static let doneKey = "migratedFromUsageAIBar"

    /// Copies every key of `legacyDomain` that `target` does not have yet. The menu bar item's
    /// saved position is renamed with it, so the item stays where the user put it.
    public static func migrate(from legacyDomain: String = legacyDomain, into target: UserDefaults = .standard) {
        guard !target.bool(forKey: doneKey) else { return }
        defer { target.set(true, forKey: doneKey) }
        guard let old = target.persistentDomain(forName: legacyDomain) else { return }
        for (key, value) in old {
            let newKey = key.replacingOccurrences(of: "UsageAIBarStatusItem", with: "BurnrateStatusItem")
            if target.object(forKey: newKey) == nil {
                target.set(value, forKey: newKey)
            }
        }
    }
}
