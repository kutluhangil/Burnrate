import Foundation
import Observation
import UsageCore

/// Tokenjutsu's settings in UserDefaults.
@MainActor @Observable
public final class LitePreferences {
    @ObservationIgnored private let defaults: UserDefaults

    /// The period the big number shows: today, week, month, year or all.
    public var period: String { didSet { defaults.set(period, forKey: "period") } }
    public var measure: Measure { didSet { defaults.set(measure.rawValue, forKey: "measure") } }
    /// "USD", "EUR" or "TRY"; until the user chooses, that of the Mac's region.
    public var currency: String { didSet { defaults.set(currency, forKey: "currency") } }
    /// The daily price list, and exchange rates while a currency other than USD is shown.
    public var updatePrices: Bool { didSet { defaults.set(updatePrices, forKey: "updatePrices") } }
    /// Today's number beside the menu bar character.
    public var menuNumber: Bool { didSet { defaults.set(menuNumber, forKey: "menuNumber") } }
    /// "Brewing…" beside the number while a tool works.
    public var menuVerb: Bool { didSet { defaults.set(menuVerb, forKey: "menuVerb") } }
    public var screen: ScreenTint { didSet { defaults.set(screen.rawValue, forKey: "screen") } }
    /// The subscription of a tool whose logs hold no limits, by tool; its windows are then estimated.
    public var plans: [String: String] { didSet { defaults.set(plans, forKey: "plans") } }
    /// What the characters wear, by tool.
    public var coats: [String: String] { didSet { defaults.set(coats, forKey: "coats") } }
    /// The CPU and memory meters.
    public var showMac: Bool { didSet { defaults.set(showMac, forKey: "showMac") } }
    /// A notification when 90 % of a limit is used.
    public var warnLimits: Bool { didSet { defaults.set(warnLimits, forKey: "warnLimits") } }
    /// The system did not let the app notify; known only after it was asked.
    public var areNoticesRefused = false
    /// Made-up usage in place of the logs, to look around without any.
    public var sampleData: Bool { didSet { defaults.set(sampleData, forKey: "sampleData") } }
    /// The first-run window was finished.
    public var setupDone: Bool { didSet { defaults.set(setupDone, forKey: "setupDone") } }

    public init(defaults: UserDefaults = .standard, region: Locale.Region? = Locale.current.region) {
        self.defaults = defaults
        period = defaults.string(forKey: "period").flatMap { Snapshot.periodIDs.contains($0) ? $0 : nil } ?? "today"
        measure = defaults.string(forKey: "measure").flatMap(Measure.init) ?? .cost
        currency = defaults.string(forKey: "currency").flatMap { CurrencyDisplay.codes.contains($0) ? $0 : nil }
            ?? CurrencyDisplay.usual(in: region)
        updatePrices = defaults.object(forKey: "updatePrices") as? Bool ?? true
        menuNumber = defaults.object(forKey: "menuNumber") as? Bool ?? true
        menuVerb = defaults.object(forKey: "menuVerb") as? Bool ?? true
        screen = defaults.string(forKey: "screen").flatMap(ScreenTint.init) ?? .color
        plans = defaults.dictionary(forKey: "plans") as? [String: String] ?? [:]
        coats = defaults.dictionary(forKey: "coats") as? [String: String] ?? [:]
        showMac = defaults.object(forKey: "showMac") as? Bool ?? true
        warnLimits = defaults.bool(forKey: "warnLimits")
        sampleData = defaults.bool(forKey: "sampleData")
        setupDone = defaults.bool(forKey: "setupDone")
    }

    public func coat(_ tool: String) -> Coat { coats[tool].flatMap(Coat.init) ?? .own }

    public func display(fx: Snapshot.ExchangeRates?) -> CurrencyDisplay {
        CurrencyDisplay.resolve(code: currency, manual: nil, fx: fx)
    }

    /// Flags for `tokenjutsu-core watch`; `providers` are the tools whose folder is open.
    public func coreFlags(providers: [String]) -> [String] {
        var flags: [String] = []
        if !updatePrices { flags.append("--offline") }
        if currency == "USD" { flags.append("--no-fx") }
        if let plan = PlanCatalog.flag(plans) { flags += ["--plan", plan] }
        let closed = LiteTools.providers.filter { !providers.contains($0) }
        if !closed.isEmpty { flags += ["--disable", closed.joined(separator: ",")] }
        return flags
    }
}
