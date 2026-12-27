import MacVitals
import SwiftUI
import UsageCore

/// What the panel asks of the app.
public struct LiteActions {
    public let openSettings: () -> Void
    public let quit: () -> Void

    public init(openSettings: @escaping () -> Void, quit: @escaping () -> Void) {
        self.openSettings = openSettings
        self.quit = quit
    }
}

/// The drop-down slab: the period and what is running, the dot-matrix sky with the total on its
/// ground, the last six hours, the week on one scale, limits, and the Mac with Keep Awake.
public struct LitePanel: View {
    let store: LiteStore
    @Bindable var prefs: LitePreferences
    let folders: FolderAccess
    let keepAwake: KeepAwake
    let actions: LiteActions
    /// A fixed time, for renders and tests.
    var clock: Date?

    public init(store: LiteStore, prefs: LitePreferences, folders: FolderAccess, keepAwake: KeepAwake, actions: LiteActions,
                clock: Date? = nil) {
        self.store = store
        self.prefs = prefs
        self.folders = folders
        self.keepAwake = keepAwake
        self.actions = actions
        self.clock = clock
    }

    public var body: some View {
        TimelineView(.everyMinute) { context in
            let now = clock ?? context.date
            let board = LiteBoard(snapshot: store.snapshot, measure: prefs.measure, at: now)
            VStack(spacing: 12) {
                LiteHeader(store: store, prefs: prefs, hasFolders: hasSource, now: now)
                SkyWell(board: board, store: store, prefs: prefs, now: now, still: clock != nil)
                if hasSource {
                    HoursRow(slots: board.slots, prefs: prefs, currency: currency)
                    Rule()
                    WeekTable(board: board, prefs: prefs, currency: currency)
                    if !board.limits.isEmpty {
                        Rule()
                        LimitRows(cards: board.limits)
                    }
                } else {
                    ConnectPrompt(prefs: prefs, openSettings: actions.openSettings)
                }
                Rule()
                LiteFooter(prefs: prefs, keepAwake: keepAwake, actions: actions, still: clock != nil)
            }
            .padding(Slab.padding)
            .frame(width: Slab.width)
            .slab()
        }
    }

    private var hasSource: Bool { prefs.sampleData || !folders.open.isEmpty }
    private var currency: CurrencyDisplay { prefs.display(fx: store.snapshot?.fx) }
}

/// The period as the title (click to change it), one line on what is running, and the clock.
private struct LiteHeader: View {
    let store: LiteStore
    @Bindable var prefs: LitePreferences
    let hasFolders: Bool
    let now: Date
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Menu {
                    Picker(L("Period"), selection: $prefs.period) {
                        ForEach(Snapshot.periodIDs, id: \.self) { Text(PeriodName.title($0)).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    HStack(spacing: 5) {
                        Text(PeriodName.title(prefs.period)).font(.system(size: 19, weight: .bold)).foregroundStyle(Ink.text)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.engraved)
                    }
                    .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(L("Period: \(PeriodName.title(prefs.period))"))
                Text(summary).font(.system(size: 11.5)).foregroundStyle(Ink.second).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            HStack(spacing: 6) {
                Circle().fill(ledColor).frame(width: 5, height: 5).shadow(color: ledColor.opacity(isLive ? 0.8 : 0), radius: 3)
                Text(status).font(.system(size: 11.5)).foregroundStyle(Ink.second)
                Text(now.formatted(.dateTime.hour().minute().locale(locale))).readout()
            }
            .frame(height: 24)
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, Slab.inset)
    }

    private var isLive: Bool { !store.working.isEmpty }
    private var ledColor: Color { prefs.sampleData ? Ink.sun : isLive ? Ink.live : Color(white: 0.35) }
    private var status: String { prefs.sampleData ? L("Sample") : isLive ? L("Live") : L("Idle") }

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

public enum PeriodName {
    public static func title(_ id: String) -> String {
        switch id {
        case "week": L("This week")
        case "month": L("This month")
        case "year": L("This year")
        case "all": L("All logs")
        default: L("Today")
        }
    }
}

/// The sunken well: the sky at this hour in the usage's weather, and the period's total on its ground.
private struct SkyWell: View {
    let board: LiteBoard
    let store: LiteStore
    let prefs: LitePreferences
    let now: Date
    let still: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        let period = store.snapshot?.periods[prefs.period]
        let currency = prefs.display(fx: store.snapshot?.fx)
        let total = prefs.measure == .cost
            ? Format.money(period?.cost ?? 0, in: currency, locale: locale)
            : Format.tokens(period?.tokens.total ?? 0, locale: locale)
        ZStack(alignment: .bottom) {
            Self.grid
            if still || reduceMotion {
                scene(tick: 0)
            } else {
                TimelineView(.periodic(from: .now, by: Slab.frame)) { context in
                    scene(tick: Int(context.date.timeIntervalSinceReferenceDate / Slab.frame) % 100_000)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                PixelText(text: total, pixel: PixelText.fit(total, sizes: [5, 4.5, 4, 3.5, 3], width: 180))
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(board.now.word).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                        .help(L("This hour beside your usual hour"))
                    Text(readout(period, currency)).readout().lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 9)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(white: 0.105))
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.55)) }
        .overlay(alignment: .bottom) { shape.stroke(.white.opacity(0.07)).offset(y: 1).mask { Rectangle().padding(.top, 60) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(PeriodName.title(prefs.period)): \(total). \(readout(period, currency)). This hour: \(board.now.word)."))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }
    private static let size = CGSize(width: CGFloat(SkyScene.cols) * Slab.pitch, height: CGFloat(SkyScene.rows) * Slab.pitch)

    private static func dot(_ x: Int, _ y: Int) -> CGRect {
        CGRect(x: CGFloat(x) * Slab.pitch + 1, y: CGFloat(y) * Slab.pitch + 1, width: Slab.dot, height: Slab.dot)
    }

    /// Every dot unlit. It never changes, so a frame draws only the lit ones over it.
    private static var grid: some View {
        Canvas { context, _ in
            var path = Path()
            for y in 0..<SkyScene.rows {
                for x in 0..<SkyScene.cols { path.addRect(dot(x, y)) }
            }
            context.fill(path, with: .color(Ink.unlit))
        }
    }

    private func scene(tick: Int) -> some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: now)
        let hour = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
        let scene = SkyScene(sky: board.now.sky(working: store.working.count), hour: hour,
                             moonAge: Sky.moonAge(now), skyline: board.skyline, tick: tick)
        return Canvas { context, _ in
            var paths: [SkyLayer: Path] = [:]
            for y in 0..<SkyScene.rows {
                for x in 0..<SkyScene.cols where scene[x, y] != .off {
                    paths[scene[x, y], default: Path()].addRect(Self.dot(x, y))
                }
            }
            for (layer, path) in paths { context.fill(path, with: .color(layer.color)) }
        }
    }

    /// The other measure, then the active time.
    private func readout(_ period: Snapshot.Period?, _ currency: CurrencyDisplay) -> String {
        guard let period else { return "" }
        let other = prefs.measure == .cost
            ? L("\(Format.tokens(period.tokens.total, locale: locale)) tokens")
            : Format.money(period.cost, in: currency, locale: locale)
        return "\(other) · \(Format.duration(period.activeS, hour: L("h"), minute: L("m")))"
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
