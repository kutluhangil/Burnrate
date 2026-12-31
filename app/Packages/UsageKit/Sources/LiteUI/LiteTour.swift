import SwiftUI
import UsageCore

/// The first run in seven short steps: what the app is, the folders to open, Claude's limits, the numbers on
/// the screen, the signs in the fight, what the mouse does there and what grows over time. The menu shows it again.
public struct LiteTour: View {
    enum Step: Int, CaseIterable { case welcome, folders, limits, screen, fight, play, grow }

    @Bindable var prefs: LitePreferences
    let folders: FolderAccess
    let done: () -> Void
    @State private var step: Step
    private let still: Bool

    public init(prefs: LitePreferences, folders: FolderAccess, done: @escaping () -> Void) {
        self.init(prefs: prefs, folders: folders, step: .welcome, still: false, done: done)
    }

    /// One step as a picture, for renders and tests.
    init(prefs: LitePreferences, folders: FolderAccess, step: Step, still: Bool, done: @escaping () -> Void) {
        self.prefs = prefs
        self.folders = folders
        self.done = done
        self.still = still
        _step = State(initialValue: step)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 19, weight: .bold)).foregroundStyle(Ink.text).accessibilityAddTraits(.isHeader)
                Text(lead).font(.system(size: 12.5)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
            }
            page
            Spacer(minLength: 0)
            controls
        }
        .controlSize(.small)
        .tint(Ink.sun)
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 20)
        .frame(width: 460, height: 474)
        .background(LinearGradient(colors: [Color(white: 0.185), Color(white: 0.125)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }

    private var title: String {
        switch step {
        case .welcome: L("Welcome to Tokenjutsu")
        case .folders: L("Open your tools' folders")
        case .limits: L("Show Claude's real limits")
        case .screen: L("What the numbers mean")
        case .fight: L("What the fight shows")
        case .play: L("Join in if you like")
        case .grow: L("What grows with your work")
        }
    }

    private var lead: String {
        switch step {
        case .welcome: L("Your AI coding tools fight for the day, and the one that uses the most tokens wins.") + " "
            + L("The app lives in the menu bar: click the character there to open it.")
        case .folders: L("The app sees nothing until you allow it. Allow the folder of each tool you use.")
        case .limits: L("Claude Code keeps its 5-hour and 7-day limits in one file, .claude.json.") + " "
            + L("Open it once to see the real percentages.")
        case .screen: L("From the top of the screen to the bottom.")
        case .fight: L("Every blow is real usage. The day ends at midnight, and the winner is announced.")
        case .play: L("The fight plays itself while you code. Your clicks only add to the fun: nobody loses health and nobody scores.")
        case .grow: L("Levels, badges and the week's card are under the ••• button of the panel.")
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: TourScene(still: still).frame(maxWidth: .infinity)
        case .folders: foldersPage
        case .limits: limitsPage
        case .screen: screenPage
        case .fight: fightPage
        case .play: playPage
        case .grow: growPage
        }
    }

    // MARK: Permissions

    private var foldersPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 11) {
                ForEach(ToolFolder.all.filter { !$0.isFile }) { FolderRow(folder: $0, folders: folders) }
            }
            .padding(12)
            .well()
            note(L("Tokenjutsu reads token counts, model names, times and project folder names.") + " "
                + L("It never keeps your prompts or the replies, and nothing leaves your Mac."))
            Rule()
            OptionRow(title: L("Sample data"), detail: L("Made-up usage in place of your logs, to look around.")) {
                Toggle(L("Sample data"), isOn: $prefs.sampleData).toggleStyle(.switch)
            }
        }
    }

    private var limitsPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            FolderRow(folder: .claudeLimits, folders: folders).padding(12).well()
            if folders.open[ToolFolder.claudeLimits.id] == nil {
                note(L("Click Allow, choose .claude.json in the window that opens, and click Allow there too."))
            }
            note(L("The limits file also holds your Claude account details; the app takes only the percentages and reset times."))
            Rule()
            OptionRow(title: L("Claude plan, to estimate its limits"),
                      detail: L("Without the file, the app estimates from your plan and marks the number with ~.")) {
                PlanPicker(provider: "claude", prefs: prefs).fixedSize()
            }
            WarningToggle(prefs: prefs)
            note(L("Not using Claude Code? Just continue. Codex and Antigravity need nothing more."))
        }
    }

    // MARK: Signs

    private var screenPage: some View {
        VStack(alignment: .leading, spacing: 15) {
            sign(L("Points: 100,000 tokens are one point. The leader's are gold.")) {
                PixelText(text: "464", pixel: 2.1, color: Ink.sun)
            }
            sign(L("How much of the 5-hour and 7-day limits is used. A ~ marks an estimate.")) { LimitReadout(limit: Self.sampleLimit) }
            sign(L("The winners of the last seven days. Click them to see yesterday's ceremony again.")) {
                HStack(spacing: 3) {
                    ForEach(Array(["claude", "codex", "claude", "antigravity", "claude"].enumerated()), id: \.offset) { Pennant(tool: $1) }
                }
            }
            sign(L("What your usage would cost at API prices. It is an estimate, not a bill.")) { PixelText(text: "$43.70", pixel: 2) }
            HStack {
                Text(L("Currency")).font(.system(size: 12.5)).foregroundStyle(Ink.text).accessibilityHidden(true)
                Spacer()
                CurrencyPicker(prefs: prefs).pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            sign(L("Click the coffee cup and your Mac stays awake until you click it again.")) { CupPicture(isOn: true, tick: 0) }
        }
    }

    private var fightPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            sign(L("The tokens just used. x8 means the eighth blow without a break.")) {
                PixelText(text: "1.2M", pixel: 2, color: Color(rgb: 0xF4C8AC))
            }
            sign(L("Each sub-agent joins as one more of the same character.")) {
                Portrait(corner: Corner(tool: "claude", isAwake: true, agents: 1))
            }
            sign(L("Turning red: more than 90 percent of the 5-hour limit is used.")) {
                Portrait(corner: Corner(tool: "claude", isAwake: true, isRaging: true))
            }
            sign(L("Golden glow: a big model is at work.")) {
                Portrait(corner: Corner(tool: "claude", isAwake: true, hasAura: true))
            }
            sign(L("The crown is yesterday's winner's, the belt last week's.")) {
                Portrait(corner: Corner(tool: "codex", isAwake: true, hasCrown: true, hasBelt: true))
            }
            sign(L("Asleep: the tool is not running.")) { Portrait(corner: Corner(tool: "antigravity")) }
        }
    }

    private var playPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            TourScene(still: still).frame(maxWidth: .infinity)
            note(L("Click a fighter to hit it, or pull it with the mouse and throw it. Try the sky and the moon too.") + " "
                + L("The bar at the bottom fills with tokens; a full one brings an ultra."))
        }
    }

    private var growPage: some View {
        let golem = BossFigure.of(.golem)
        return VStack(alignment: .leading, spacing: 12) {
            sign(L("Levels: every token counts. They bring coloured belts and new coats.")) {
                Portrait(corner: Corner(tool: "codex", isAwake: true, level: 30, coat: .gold))
            }
            sign(L("Badges for good days, long streaks and hard blows.")) {
                HStack(spacing: 8) { ForEach([Badge.wildfire, .bossSlayer], id: \.self) { PixelArtView(art: $0.art, pixel: 3) } }
            }
            sign(L("The weekly boss: all tools fight it together. It falls when you reach an average week's tokens.")) {
                PixelArtView(art: golem.face, inks: golem.colors, pixel: 1.6, gap: 0.2)
            }
            sign(L("The week's card: winner, hardest blow and cost in one picture, to share or save.")) {
                PixelText(text: "CLAUDE", pixel: 2, color: LiteTools.color("claude"))
            }
            sign(L("A desktop widget with the score and the limits. Add it from Edit Widgets on the desktop.")) {
                Image(systemName: "rectangle.on.rectangle").font(.system(size: 22)).foregroundStyle(Ink.second)
            }
        }
    }

    private static let sampleLimit: LiteBoard.ToolLimit = {
        let store = LiteStore()
        store.rehearse(SampleData.events())
        let limits = LiteBoard(snapshot: store.snapshot).limits
        return limits.first { $0.id == "claude" } ?? LiteBoard.ToolLimit(id: "claude", windows: [])
    }()

    private func sign(_ text: String, @ViewBuilder picture: () -> some View) -> some View {
        HStack(spacing: 16) {
            picture().frame(width: 92).accessibilityHidden(true)
            Text(text).font(.system(size: 12.5)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Moving on

    private var controls: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(Step.allCases, id: \.self) { Rectangle().fill($0 == step ? Ink.sun : Ink.off).frame(width: 7, height: 7) }
            }
            .accessibilityElement()
            .accessibilityLabel(L("Step \(String(step.rawValue + 1)) of \(String(Step.allCases.count))"))
            Spacer()
            if step != Step.allCases.first {
                Button(L("Back")) { move(-1) }.buttonStyle(SlabButton())
            }
            Button(step == Step.allCases.last ? L("Start") : L("Continue")) { move(1) }
                .buttonStyle(SlabButton(prominent: true)).keyboardShortcut(.defaultAction)
        }
    }

    /// Reads the step at the time of the press: SwiftUI keeps the first action it was given for a keyboard shortcut.
    private func move(_ by: Int) {
        if let next = Step(rawValue: step.rawValue + by) { step = next } else { done() }
    }
}

/// The screen with a made-up fight on it.
private struct TourScene: View {
    let still: Bool
    @State private var store = LiteStore()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let corners = [Corner(tool: "claude", isAwake: true, agents: 1, combo: 8),
                                  Corner(tool: "codex", isAwake: true, hasCrown: true), Corner(tool: "antigravity", isAwake: true)]

    init(still: Bool) {
        self.still = still
        let store = LiteStore()
        store.rehearse(SampleData.events())
        _store = State(initialValue: store)
    }

    var body: some View {
        let now = Date.now
        let standings = Standings(snapshot: store.snapshot, fighters: Standings.corners, at: now)
        VStack(spacing: 0) {
            ScoreStrip(standings: standings, limits: LiteBoard(snapshot: store.snapshot).limits)
            ZStack(alignment: .top) {
                ArenaView(corners: Self.corners, standings: standings, store: store, now: now, still: still || reduceMotion,
                          rehearsal: still || reduceMotion ? 9 : 0, isShow: true, replay: .constant(0), savePicture: { _, _ in })
                PennantRow(standings: standings, now: now) {}
            }
        }
        .frame(width: ArenaView.size.width)
        .background(Ink.well)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// One character in one state, cut out of the arena. It stands still: a fighter that moves would leave the little window.
private struct Portrait: View {
    let corner: Corner
    @State private var fight: Fight

    private static let picture = ArenaPicture(place: ArenaPlace(ground: .space, light: .moon))
    private static let size = CGSize(width: 32, height: 20)
    /// Points between two dots; smaller than in the arena.
    private static let pitch: CGFloat = 2

    init(corner: Corner) {
        self.corner = corner
        let fight = Fight(seed: 1)
        fight.update(corners: [corner], leader: nil, lava: 0)
        fight.step(40)
        _fight = State(initialValue: fight)
    }

    var body: some View {
        Canvas { context, size in
            guard let image = Self.picture.frame(of: fight).image()?.cropping(to: cut) else { return }
            context.draw(Image(decorative: image, scale: 1).interpolation(.none), in: CGRect(origin: .zero, size: size))
        }
        .frame(width: Self.size.width * Self.pitch, height: Self.size.height * Self.pitch)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    /// The dots around the character and the sub-agent to its right.
    private var cut: CGRect {
        let left = (fight.head(0)?.x ?? 0) - (corner.agents > 0 ? 4 : 9)
        let top = Double(Raster.rows - Raster.floor) - Self.size.height + 3
        return CGRect(origin: CGPoint(x: left, y: top), size: Self.size)
    }
}
