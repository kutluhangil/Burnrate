import Foundation
import Observation
import UsageCore

/// Text next to the menu bar character.
public enum MenuText: String, CaseIterable, Sendable {
    case none, todayCost, weekCost, todayTokens
}

/// The menu bar character.
public enum Mascot: String, CaseIterable, Sendable, Identifiable {
    case auto, bit, unicode, helix, levitate, spark, orbit, bars, none
    public var id: String { rawValue }

    /// Resolves `.auto` to the working provider's signature animation.
    public func resolved(for provider: String) -> Mascot {
        guard self == .auto else { return self }
        switch provider {
        case "claude": return .unicode
        case "codex": return .helix
        case "antigravity": return .levitate
        case "gemini": return .spark
        default: return .unicode
        }
    }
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
    public var showWorkingText: Bool { didSet { defaults.set(showWorkingText, forKey: "showWorkingText") } }
    public var showWorkingTimer: Bool { didSet { defaults.set(showWorkingTimer, forKey: "showWorkingTimer") } }
    public var sound: CompletionSound { didSet { defaults.set(sound.rawValue, forKey: "sound") } }
    /// Provider ids the core should skip.
    public var disabledProviders: Set<String> { didSet { defaults.set(Array(disabledProviders).sorted(), forKey: "disabled") } }
    public var refreshPrices: Bool { didSet { defaults.set(refreshPrices, forKey: "refreshPrices") } }
    /// Monthly subscription fees in USD, by provider id.
    public var subscriptions: [String: Double] { didSet { defaults.set(subscriptions, forKey: "subscriptions") } }
    /// "USD", "EUR" or "TRY".
    public var currency: String { didSet { defaults.set(currency, forKey: "currency") } }
    /// Download ECB rates daily (only while a currency other than USD is chosen).
    public var fetchRates: Bool { didSet { defaults.set(fetchRates, forKey: "fetchRates") } }
    /// Rates typed in by hand, units per US dollar, by currency code. They win over downloads.
    public var manualRates: [String: Double] { didSet { defaults.set(manualRates, forKey: "manualRates") } }
    /// Spending limits in USD; 0 means none.
    public var dailyBudget: Double { didSet { defaults.set(dailyBudget, forKey: "dailyBudget") } }
    public var monthlyBudget: Double { didSet { defaults.set(monthlyBudget, forKey: "monthlyBudget") } }
    /// Extra panel sections, all off by default so the panel stays simple.
    public var showProviderDetails: Bool { didSet { defaults.set(showProviderDetails, forKey: "showProviderDetails") } }
    public var showProjects: Bool { didSet { defaults.set(showProjects, forKey: "showProjects") } }
    public var showLast30: Bool { didSet { defaults.set(showLast30, forKey: "showLast30") } }
    public var showCoverage: Bool { didSet { defaults.set(showCoverage, forKey: "showCoverage") } }
    /// Subscription limits: reads the tools' stored sign-in and calls their usage endpoints.
    public var showQuotas: Bool { didSet { defaults.set(showQuotas, forKey: "showQuotas") } }
    /// ⌥⌘U opens the panel from anywhere.
    public var panelHotkey: Bool { didSet { defaults.set(panelHotkey, forKey: "panelHotkey") } }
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
        showWorkingText = defaults.object(forKey: "showWorkingText") as? Bool ?? true
        showWorkingTimer = defaults.bool(forKey: "showWorkingTimer")
        sound = defaults.string(forKey: "sound").flatMap(CompletionSound.init) ?? .longTurns
        disabledProviders = Set(defaults.stringArray(forKey: "disabled") ?? [])
        refreshPrices = defaults.object(forKey: "refreshPrices") as? Bool ?? true
        subscriptions = defaults.dictionary(forKey: "subscriptions") as? [String: Double] ?? [:]
        language = defaults.string(forKey: "language").flatMap(AppLanguage.init) ?? .system
        currency = defaults.string(forKey: "currency").flatMap { CurrencyDisplay.codes.contains($0) ? $0 : nil } ?? "USD"
        fetchRates = defaults.object(forKey: "fetchRates") as? Bool ?? true
        manualRates = defaults.dictionary(forKey: "manualRates") as? [String: Double] ?? [:]
        dailyBudget = defaults.double(forKey: "dailyBudget")
        monthlyBudget = defaults.double(forKey: "monthlyBudget")
        showProviderDetails = defaults.bool(forKey: "showProviderDetails")
        showProjects = defaults.bool(forKey: "showProjects")
        showLast30 = defaults.bool(forKey: "showLast30")
        showCoverage = defaults.bool(forKey: "showCoverage")
        panelHotkey = defaults.bool(forKey: "panelHotkey")
        showQuotas = defaults.bool(forKey: "showQuotas")
    }

    /// Periods offered in the panel's picker.
    public var periods: [String] {
        var ids = Snapshot.periodIDs
        if showLast30 { ids.insert(Snapshot.last30, at: 3) }
        return ids
    }

    /// How costs are shown, given the rates the core last reported.
    public func display(fx: Snapshot.ExchangeRates?) -> CurrencyDisplay {
        CurrencyDisplay.resolve(code: currency, manual: manualRates[currency], fx: fx)
    }

    /// Flags for `usageai-core watch` that follow these settings.
    public var coreFlags: [String] {
        var flags: [String] = []
        if !refreshPrices { flags.append("--offline") }
        if currency == "USD" || !fetchRates { flags.append("--no-fx") }
        if showQuotas { flags.append("--quotas") }
        if !disabledProviders.isEmpty { flags += ["--disable", disabledProviders.sorted().joined(separator: ",")] }
        return flags
    }

    /// Monthly fees summed over the providers that have one.
    public var monthlySubscription: Double { subscriptions.values.filter { $0 > 0 }.reduce(0, +) }
}
