import MacVitals
import SwiftUI
import UsageCore

/// What the panel asks of the app.
public struct LiteActions {
    public let openSettings: () -> Void
    /// Shows the first run's steps again.
    public let openTour: () -> Void
    /// Shows the levels and badges.
    public let openHonours: () -> Void
    /// Shows the week's card, to save or share.
    public let openWeek: () -> Void
    /// Asks for the file with Claude Code's limits.
    public let readClaudeLimits: () -> Void
    /// Saves a picture (PNG) under a name where the user chooses.
    public let savePicture: (Data, String) -> Void
    public let quit: () -> Void

    public init(openSettings: @escaping () -> Void, openTour: @escaping () -> Void, openHonours: @escaping () -> Void,
                openWeek: @escaping () -> Void, readClaudeLimits: @escaping () -> Void,
                savePicture: @escaping (Data, String) -> Void, quit: @escaping () -> Void) {
        self.openSettings = openSettings
        self.openTour = openTour
        self.openHonours = openHonours
        self.openWeek = openWeek
        self.readClaudeLimits = readClaudeLimits
        self.savePicture = savePicture
        self.quit = quit
    }
}

/// The drop-down slab: what is running, the period, the screen with the score, the fight and the
/// total, then what each tool used.
public struct LitePanel: View {
    let store: LiteStore
    @Bindable var prefs: LitePreferences
    let folders: FolderAccess
    let keepAwake: KeepAwake
    let actions: LiteActions
    /// The tallest the panel may be on its screen; the tools scroll inside it past that.
    let maxHeight: CGFloat
    /// A fixed time, for renders and tests.
    var clock: Date?
    /// Seconds into a made-up fight that a render shows.
    var rehearsal = 0.0

    public init(store: LiteStore, prefs: LitePreferences, folders: FolderAccess, keepAwake: KeepAwake, actions: LiteActions,
                maxHeight: CGFloat = .infinity, clock: Date? = nil, rehearsal: Double = 0) {
        self.store = store
        self.prefs = prefs
        self.folders = folders
        self.keepAwake = keepAwake
        self.actions = actions
        self.maxHeight = maxHeight
        self.clock = clock
        self.rehearsal = rehearsal
    }

    public var body: some View {
        TimelineView(.everyMinute) { context in
            let now = clock ?? context.date
            let board = LiteBoard(snapshot: store.snapshot, period: prefs.period, working: store.cast)
            VStack(spacing: 10) {
                LiteHeader(store: store, prefs: prefs, hasFolders: hasSource, now: now)
                PeriodTabs(period: $prefs.period)
                ArenaWell(board: board, store: store, prefs: prefs, now: now, still: isStill, rehearsal: rehearsal,
                          reading: hasSource ? store.blankProgress : nil, savePicture: actions.savePicture)
                if hasSource, !board.limits.isEmpty {
                    LimitNotes(limits: board.limits, prefs: prefs, now: now,
                               readClaudeLimits: canAskLimits ? actions.readClaudeLimits : nil)
                }
                if !hasSource {
                    ConnectPrompt(prefs: prefs, openSettings: actions.openSettings)
                } else if board.tools.isEmpty {
                    EmptyView()
                } else if isStill {
                    ToolsTile(board: board, currency: currency)
                } else {
                    ScrollView { ToolsTile(board: board, currency: currency) }
                        .scrollIndicators(.never)
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(maxHeight: max(maxHeight - Self.chrome, 60))
                }
                LiteFooter(prefs: prefs, keepAwake: keepAwake, actions: actions, still: isStill)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(Slab.padding)
            .frame(width: Slab.width)
            .slab()
            .tinted(prefs.screen)
        }
    }

    /// The height of everything but the tools.
    private static let chrome: CGFloat = 470
    private var isStill: Bool { clock != nil }
    private var canAskLimits: Bool { !prefs.sampleData && folders.open[ToolFolder.claudeLimits.id] == nil }
    private var hasSource: Bool { prefs.sampleData || !folders.open.isEmpty }
    private var currency: CurrencyDisplay { prefs.display(fx: store.snapshot?.fx) }
}

/// One line on what is running, and the clock.
private struct LiteHeader: View {
    let store: LiteStore
    let prefs: LitePreferences
    let hasFolders: Bool
    let now: Date
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 7) {
            Rectangle().fill(ledColor).frame(width: Slab.dot, height: Slab.dot).shadow(color: ledColor.opacity(isLive ? 0.8 : 0), radius: 3)
            Text(summary).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 12)
            if prefs.sampleData { Text(L("Sample")).engraved().fixedSize() }
            Text(now.formatted(.dateTime.hour().minute().locale(locale))).readout().fixedSize()
        }
        .padding(.horizontal, Slab.inset)
        .accessibilityElement(children: .combine)
    }

    private var isLive: Bool { !store.working.isEmpty }
    private var ledColor: Color { isLive ? Ink.live : Color(white: 0.35) }

    private var summary: String {
        if !hasFolders { return L("No folder open yet") }
        if store.problem != nil { return L("The reader stopped; starting it again") }
        if let progress = store.scanProgress { return L("Reading the logs, \(Int(progress * 100).formatted(.percent.locale(locale)))") }
        guard let lead = store.lead else { return L("Nothing running") }
        let others = store.working.count - 1
        let name = "\(LiteTools.name(lead.provider)) · \(lead.project)"
        return others > 0 ? L("\(name) and \(String(others)) more") : name
    }
}

/// The period every number under it counts.
private struct PeriodTabs: View {
    @Binding var period: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Snapshot.periodIDs, id: \.self) { id in
                let isChosen = id == period
                Button { period = id } label: {
                    Text(PeriodName.short(id)).font(.system(size: 12, weight: isChosen ? .semibold : .medium))
                        .foregroundStyle(isChosen ? Color(white: 0.1) : Ink.second)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isChosen ? Ink.sun : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(3)
        .well(radius: 11)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Period"))
    }
}

enum PeriodName {
    static func title(_ id: String) -> String {
        switch id {
        case "week": L("This week")
        case "month": L("This month")
        case "year": L("This year")
        case "all": L("All logs")
        default: L("Today")
        }
    }

    static func short(_ id: String) -> String {
        switch id {
        case "week": L("Week")
        case "month": L("Month")
        case "year": L("Year")
        case "all": L("All")
        default: L("Today")
        }
    }
}

/// In place of the numbers until a folder is open.
private struct ConnectPrompt: View {
    let prefs: LitePreferences
    let openSettings: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(L("Open the folder of a tool you use and its usage shows up here. Nothing leaves your Mac."))
                .font(.system(size: 12.5)).foregroundStyle(Ink.second).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(L("Open folders…"), action: openSettings).buttonStyle(SlabButton(prominent: true))
                Button(L("Look around with sample data")) { prefs.sampleData = true }.buttonStyle(SlabButton())
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
    }
}

/// A button pressed out of the slab.
struct SlabButton: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(prominent ? Color(white: 0.1) : Ink.text)
            .padding(.horizontal, 13)
            .frame(height: 28)
            .background(Capsule().fill(prominent ? Ink.sun : Color(white: 0.25)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}
