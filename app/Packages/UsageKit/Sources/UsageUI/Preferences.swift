import Foundation
import Observation
import UsageCore

/// Text next to the menu bar character.
public enum MenuText: String, CaseIterable, Sendable {
    case none, todayCost, weekCost, todayTokens, tightestLimit
}

/// The menu bar character.
public enum Mascot: String, CaseIterable, Sendable, Identifiable {
    case claude, none
    public var id: String { rawValue }

    /// Migrates legacy stored mascot identifiers (such as `"bit"` or `"auto"`) to `.claude`.
    public static func fromStored(_ raw: String?) -> Mascot {
        raw == Mascot.none.rawValue ? .none : .claude
    }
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
    public var showWorkingText: Bool { didSet { defaults.set(showWorkingText, forKey: "showWorkingText") } }
    public var showWorkingTimer: Bool { didSet { defaults.set(showWorkingTimer, forKey: "showWorkingTimer") } }
    /// Every frame of the character instead of every second one; off by default to save CPU.
    public var smoothCharacter: Bool { didSet { defaults.set(smoothCharacter, forKey: "smoothCharacter") } }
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
    public var showLast30: Bool { didSet { defaults.set(showLast30, forKey: "showLast30") } }
    /// Subscription limits: reads the tools' stored sign-in and calls their usage endpoints.
    public var showQuotas: Bool { didSet { defaults.set(showQuotas, forKey: "showQuotas") } }
    /// The plan tier picked per provider (claude, copilot), for the core's estimated limits.
    public var plans: [String: String] { didSet { defaults.set(plans, forKey: "plans") } }
    /// A notification when a limit read on this Mac or over the network passes 80 % and 100 %.
    public var limitAlerts: Bool { didSet { defaults.set(limitAlerts, forKey: "limitAlerts") } }
    /// The Mac section is folded open; remembered between panel openings.
    public var macOpen: Bool { didSet { defaults.set(macOpen, forKey: "macOpen") } }
    /// Notifications for a hot CPU, a nearly full disk, critical memory and unhealthy containers.
    public var systemAlerts: Bool { didSet { defaults.set(systemAlerts, forKey: "systemAlerts") } }
    /// Keeps the dashboard's 7-day system history (one reading every 5 minutes).
    public var systemHistory: Bool { didSet { defaults.set(systemHistory, forKey: "systemHistory") } }
    /// The Overview page's boxes in the user's order, hidden ones included.
    public var panelOrder: [PanelTile] { didSet { defaults.set(panelOrder.map(\.rawValue), forKey: "panelOrder") } }
    /// Boxes taken off the Overview page.
    public var hiddenTiles: Set<PanelTile> {
        didSet { defaults.set(hiddenTiles.map(\.rawValue).sorted(), forKey: "hiddenTiles") }
    }
    /// The panel opens on the page of the tool that is working, instead of Overview.
    public var followActiveTool: Bool { didSet { defaults.set(followActiveTool, forKey: "followActiveTool") } }
    /// "48°" before the menu bar text: the CPU sensors' average.
    public var menuTemperature: Bool { didSet { defaults.set(menuTemperature, forKey: "menuTemperature") } }
    /// The first-run welcome was finished.
    public var welcomeDone: Bool { didSet { defaults.set(welcomeDone, forKey: "welcomeDone") } }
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
        character = Mascot.fromStored(defaults.string(forKey: "character"))
        showWorkingText = defaults.object(forKey: "showWorkingText") as? Bool ?? true
        showWorkingTimer = defaults.bool(forKey: "showWorkingTimer")
        smoothCharacter = defaults.bool(forKey: "smoothCharacter")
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
        showLast30 = defaults.bool(forKey: "showLast30")
        panelHotkey = defaults.bool(forKey: "panelHotkey")
        showQuotas = defaults.bool(forKey: "showQuotas")
        plans = defaults.dictionary(forKey: "plans") as? [String: String] ?? [:]
        limitAlerts = defaults.object(forKey: "limitAlerts") as? Bool ?? true
        welcomeDone = defaults.bool(forKey: "welcomeDone")
        macOpen = defaults.object(forKey: "macOpen") as? Bool ?? true
        menuTemperature = defaults.bool(forKey: "menuTemperature")
        panelOrder = PanelTile.order(from: defaults.stringArray(forKey: "panelOrder"))
        hiddenTiles = defaults.stringArray(forKey: "hiddenTiles").map { Set($0.compactMap(PanelTile.init(rawValue:))) }
            ?? Self.hiddenBefore(defaults)
        followActiveTool = defaults.object(forKey: "followActiveTool") as? Bool ?? true
        systemAlerts = defaults.object(forKey: "systemAlerts") as? Bool ?? true
        systemHistory = defaults.object(forKey: "systemHistory") as? Bool ?? true
    }

    /// The boxes the Overview page shows, in order.
    public var visibleTiles: [PanelTile] { panelOrder.filter { !hiddenTiles.contains($0) } }

    public func isShown(_ tile: PanelTile) -> Bool { !hiddenTiles.contains(tile) }

    public func setShown(_ tile: PanelTile, _ on: Bool) {
        if on { hiddenTiles.remove(tile) } else { hiddenTiles.insert(tile) }
    }

    public func resetLayout() {
        panelOrder = PanelTile.allCases
        hiddenTiles = PanelTile.hiddenByDefault
    }

    /// The Mac section (CPU, memory, temperature, disk, health); also what the Mac monitor reads for.
    public var showMac: Bool {
        get { isShown(.mac) }
        set { setShown(.mac, newValue) }
    }

    /// The Docker section, shown only where Docker is installed. Off until the user adds it.
    public var showDocker: Bool {
        get { isShown(.docker) }
        set { setShown(.docker, newValue) }
    }

    public var showProjects: Bool {
        get { isShown(.projects) }
        set { setShown(.projects, newValue) }
    }

    public var showCoverage: Bool {
        get { isShown(.coverage) }
        set { setShown(.coverage, newValue) }
    }

    /// Hidden boxes carried over from the switches that came before the layout: Projects and
    /// coverage were off unless turned on, Mac on unless turned off, and Docker now starts off.
    private static func hiddenBefore(_ defaults: UserDefaults) -> Set<PanelTile> {
        var hidden: Set<PanelTile> = [.docker]
        if !defaults.bool(forKey: "showProjects") { hidden.insert(.projects) }
        if !defaults.bool(forKey: "showCoverage") { hidden.insert(.coverage) }
        if defaults.object(forKey: "showMac") as? Bool == false { hidden.insert(.mac) }
        return hidden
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

    /// Flags for `burnrate-core watch` that follow these settings.
    public var coreFlags: [String] {
        var flags: [String] = []
        if !refreshPrices { flags.append("--offline") }
        if currency == "USD" || !fetchRates { flags.append("--no-fx") }
        if showQuotas { flags.append("--quotas") }
        if let plan = PlanCatalog.flag(plans) { flags += ["--plan", plan] }
        if !disabledProviders.isEmpty { flags += ["--disable", disabledProviders.sorted().joined(separator: ",")] }
        return flags
    }

    /// Monthly fees summed over the providers that have one.
    public var monthlySubscription: Double { subscriptions.values.filter { $0 > 0 }.reduce(0, +) }
}
