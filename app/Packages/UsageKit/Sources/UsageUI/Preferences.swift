import Foundation
import Observation

/// Text next to the menu bar character.
public enum MenuText: String, CaseIterable, Sendable {
    case none, todayCost, weekCost, todayTokens
}

/// The menu bar character.
public enum Mascot: String, CaseIterable, Sendable, Identifiable {
    case bit, orbit, bars, none
    public var id: String { rawValue }
}

public enum CharacterColor: String, CaseIterable, Sendable {
    case provider, monochrome
}

public enum CompletionSound: String, CaseIterable, Sendable {
    case off, everyTurn, longTurns
}

public enum AppLanguage: String, CaseIterable, Sendable {
    case system, en, tr
}

/// User settings in UserDefaults.
@MainActor @Observable
public final class Preferences {
    private let defaults: UserDefaults

    public var menuText: MenuText { didSet { defaults.set(menuText.rawValue, forKey: "menuText") } }
    public var defaultPeriod: String { didSet { defaults.set(defaultPeriod, forKey: "defaultPeriod") } }
    public var character: Mascot { didSet { defaults.set(character.rawValue, forKey: "character") } }
    public var characterColor: CharacterColor { didSet { defaults.set(characterColor.rawValue, forKey: "characterColor") } }
    public var sound: CompletionSound { didSet { defaults.set(sound.rawValue, forKey: "sound") } }
    /// Provider ids the core should skip.
    public var disabledProviders: Set<String> { didSet { defaults.set(Array(disabledProviders).sorted(), forKey: "disabled") } }
    public var refreshPrices: Bool { didSet { defaults.set(refreshPrices, forKey: "refreshPrices") } }
    /// Monthly subscription fees in USD, by provider id.
    public var subscriptions: [String: Double] { didSet { defaults.set(subscriptions, forKey: "subscriptions") } }
    public var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: "language")
            if language == .system {
                defaults.removeObject(forKey: "AppleLanguages")
            } else {
                defaults.set([language.rawValue], forKey: "AppleLanguages")
            }
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        menuText = defaults.string(forKey: "menuText").flatMap(MenuText.init) ?? .todayCost
        defaultPeriod = defaults.string(forKey: "defaultPeriod") ?? "today"
        character = defaults.string(forKey: "character").flatMap(Mascot.init) ?? .bit
        characterColor = defaults.string(forKey: "characterColor").flatMap(CharacterColor.init) ?? .provider
        sound = defaults.string(forKey: "sound").flatMap(CompletionSound.init) ?? .longTurns
        disabledProviders = Set(defaults.stringArray(forKey: "disabled") ?? [])
        refreshPrices = defaults.object(forKey: "refreshPrices") as? Bool ?? true
        subscriptions = defaults.dictionary(forKey: "subscriptions") as? [String: Double] ?? [:]
        language = defaults.string(forKey: "language").flatMap(AppLanguage.init) ?? .system
    }

    /// Flags for `usageai-core watch` that follow these settings.
    public var coreFlags: [String] {
        var flags: [String] = []
        if !refreshPrices { flags.append("--offline") }
        if !disabledProviders.isEmpty { flags += ["--disable", disabledProviders.sorted().joined(separator: ",")] }
        return flags
    }

    /// Monthly fees summed over the providers that have one.
    public var monthlySubscription: Double { subscriptions.values.filter { $0 > 0 }.reduce(0, +) }
}
