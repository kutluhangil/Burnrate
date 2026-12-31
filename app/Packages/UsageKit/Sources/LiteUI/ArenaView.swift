import SwiftUI

/// The fight on the screen. It runs while the panel is open and slows to a breath while everyone
/// sleeps.
struct ArenaView: View {
    static let size = CGSize(width: 368, height: 226)
    /// Points between two dots.
    private static let pitch: CGFloat = 3
    private static let busy = Duration.milliseconds(45)
    private static let rest = Duration.milliseconds(600)
    private static let roundLength = 3400.0

    let corners: [Corner]
    let standings: Standings
    let store: LiteStore
    private let boss: WeekBoss?
    let now: Date
    /// A picture instead of a fight: Reduce Motion, renders and tests.
    let still: Bool
    /// Seconds of a made-up fight before the still picture.
    var rehearsal = 0.0
    let isShow: Bool
    let savePicture: (Data, String) -> Void
    @Binding var replay: Int

    @State private var fight: Fight
    @State private var picture: ArenaPicture
    @State private var frame = 0
    @State private var ceremony: Ceremony?
    @State private var roundAt: Double?
    /// Raised to wake the loop when the mouse stirs a sleeping arena.
    @State private var pulse = 0
    @State private var isDragging = false
    @Environment(\.locale) private var locale

    init(corners: [Corner], standings: Standings, store: LiteStore, now: Date, still: Bool, rehearsal: Double, isShow: Bool,
         replay: Binding<Int>, savePicture: @escaping (Data, String) -> Void) {
        self.corners = corners
        self.standings = standings
        self.store = store
        self.now = now
        boss = store.boss(at: now)
        self.still = still
        self.rehearsal = rehearsal
        self.isShow = isShow
        self.savePicture = savePicture
        _replay = replay
        let fight = rehearsal > 0 ? Fight(seed: 7, isShow: true) : Fight(isShow: isShow)
        fight.update(corners: corners, leader: Self.leader(standings), lava: ArenaPlace.lava(at: now), boss: boss)
        for _ in 0..<Int(rehearsal * 25) { fight.step(40) }
        _fight = State(initialValue: fight)
        _picture = State(initialValue: ArenaPicture(place: ArenaPlace(at: now)))
    }

    private static func leader(_ s: Standings) -> Int? { s.leader.flatMap(s.fighters.firstIndex) }

    var body: some View {
        Canvas { context, _ in
            _ = frame
            draw(&context)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(Rectangle())
        .gesture(mouse, isEnabled: !still)
        .overlay(alignment: .top) {
            if let ceremony {
                CeremonyBanner(ceremony: ceremony) { save(ceremony) }
                    .padding(.top, 14)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .clipped()
        .onAppear(perform: enter)
        .onDisappear { store.isWatched = false }
        .onChange(of: Course(corners: corners, leader: Self.leader(standings), boss: boss, now: now)) { follow() }
        .onChange(of: store.calls) { answer() }
        .onChange(of: replay) { if let c = store.ceremony(standings) { celebrate(c) } }
        .task(id: pulse) { await run() }
    }

    /// A change of these must reach the fight.
    private struct Course: Equatable {
        let corners: [Corner], leader: Int?, boss: WeekBoss?, now: Date
    }

    // MARK: The fight's course

    private func run() async {
        guard !still else { return }
        let clock = ContinuousClock()
        var last = clock.now
        while !Task.isCancelled {
            try? await clock.sleep(for: fight.isBusy ? Self.busy : Self.rest)
            let wall = last.duration(to: clock.now)
            last = clock.now
            fight.step(Double(wall.components.attoseconds) / 1e15 + Double(wall.components.seconds) * 1000)
            if ceremony != nil, fight.party == nil { withAnimation(.easeIn(duration: 0.2)) { ceremony = nil } }
            frame &+= 1
        }
    }

    // MARK: The mouse

    /// A click hits; pulling a fighter picks it up, and letting go throws it.
    private var mouse: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let at = Self.dot(value.location)
                if isDragging { return fight.carry(to: at.x, at.y) }
                guard hypot(value.translation.width, value.translation.height) > 6 else { return }
                let from = Self.dot(value.startLocation)
                isDragging = fight.grab(from.x, from.y)
                if isDragging { stir() }
            }
            .onEnded { value in
                if isDragging {
                    fight.release(value.velocity.width / Self.pitch, -value.velocity.height / Self.pitch)
                } else {
                    let at = Self.dot(value.location)
                    fight.poke(at.x, at.y)
                }
                isDragging = false
                stir()
            }
    }

    /// Answers the mouse at once, also when the loop is taking its long breaths.
    private func stir() {
        frame &+= 1
        pulse &+= 1
    }

    private func enter() {
        guard rehearsal == 0 else { return }
        store.isWatched = true
        follow()
        answer()
    }

    private func follow() {
        guard rehearsal == 0 else { return }
        let place = ArenaPlace(at: now)
        if place != picture.place { picture = ArenaPicture(place: place) }
        fight.update(corners: corners, leader: Self.leader(standings), lava: ArenaPlace.lava(at: now), boss: boss)
        if let c = store.takeCeremony(standings) { celebrate(c) }
        if place.light == .redMoon, standings.isClose, roundAt == nil, ceremony == nil { roundAt = fight.clock }
        frame &+= 1
    }

    private func answer() {
        let calls = store.takeCalls()
        guard !still, ceremony == nil else { return }
        for call in calls {
            switch call {
            case .blow(let tool, let tokens): team(tool).map { fight.blow(team: $0, tokens: tokens) }
            case .rise(let tool): team(tool).map { fight.rise(team: $0) }
            case .lead(let from, let to): if let from = team(from), let to = team(to) { fight.passFlame(from: from, to: to) }
            case .news(.level(let tool, let level)):
                fight.announce(.level(LiteTools.shortName(tool), level), team: team(tool) ?? 0)
            case .news(.badge(let badge)): fight.announce(.badge(badge))
            case .bossDown: fight.slay()
            }
        }
    }

    private func team(_ tool: String) -> Int? { corners.firstIndex { $0.tool == tool } }

    private func celebrate(_ c: Ceremony) {
        fight.celebrate(team: team(c.winner))
        withAnimation(.spring(duration: 0.45, bounce: 0.35)) { ceremony = c }
        guard still else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(Int(Fight.partyLength)))
            fight.endParty()
            ceremony = nil
            frame &+= 1
        }
    }

    private func save(_ c: Ceremony) {
        guard let data = CeremonyCard.picture(c, locale: locale) else { return }
        savePicture(data, "Tokenjutsu \(LiteBoard.key(c.date, .current)).png")
    }

    // MARK: Drawing

    private static let whole = CGRect(x: 0, y: 0, width: CGFloat(Raster.columns) * pitch, height: CGFloat(Raster.rows) * pitch)

    /// The gaps between the dots, drawn over the picture.
    private static let gaps: Path = {
        var path = Path()
        for x in 0...Raster.columns { path.addRect(CGRect(x: CGFloat(x) * pitch - 0.5, y: 0, width: 0.5, height: whole.height)) }
        for y in 0...Raster.rows { path.addRect(CGRect(x: 0, y: CGFloat(y) * pitch - 0.5, width: whole.width, height: 0.5)) }
        return path
    }()

    private func draw(_ context: inout GraphicsContext) {
        guard let image = picture.frame(of: fight).image() else { return }
        let shake = fight.shake, beat = fight.clock * 0.09
        context.translateBy(x: (sin(beat) * shake / 2).rounded(), y: (cos(beat * 1.3) * shake / 2).rounded())
        context.draw(Image(decorative: image, scale: 1).interpolation(.none), in: Self.whole)
        context.fill(Self.gaps, with: .color(Ink.well))
        numbers(context)
        combos(context)
        if let cry = fight.cry { shout(context, cry, fight.clock - cry.start) }
        if let roundAt { lastRound(context, fight.clock - roundAt) }
    }

    /// A place in the arena on the screen.
    private static func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x * pitch, y: CGFloat(Raster.rows - Raster.floor) * pitch - y * pitch)
    }

    /// The dot under a place on the screen.
    static func dot(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x / pitch, y: CGFloat(Raster.rows - Raster.floor) - p.y / pitch)
    }

    private func numbers(_ context: GraphicsContext) {
        for n in fight.numbers {
            let k = (fight.time - n.start) / n.length, pixel = n.pixel * (k < 0.08 ? 1.5 : 1)
            let at = Self.point(n.x, n.y)
            var layer = context
            layer.opacity = k > 0.75 ? (1 - k) * 4 : 1
            write(n.text, pixel, at: CGPoint(x: at.x, y: at.y - 16 * k), rgb: Raster.mix(fight.color(n.team), 0xFFFFFF, 0.5), in: layer)
        }
    }

    /// "x8" over a tool that lands blows without a break.
    private func combos(_ context: GraphicsContext) {
        guard fight.party == nil else { return }
        for (team, corner) in corners.enumerated() where corner.combo > 1 && corner.isAwake {
            guard let b = fight.head(team), !b.isDown else { continue }
            let pixel = corner.combo < 10 ? 1.5 : corner.combo < 25 ? 1.8 : 2.1
            write("x\(corner.combo)", pixel, at: Self.point(b.x + (b.face > 0 ? -4 : 18), b.y + 6), rgb: 0xDCB364, in: context)
        }
    }

    private func write(_ text: String, _ pixel: CGFloat, at: CGPoint, rgb: UInt32, in context: GraphicsContext) {
        let size = PixelText.size(text, pixel: pixel)
        let x = min(max(at.x - size.width / 2, 5), Self.size.width - size.width - 5), y = max(at.y - size.height, 20)
        let path = PixelText.path(text, pixel: pixel).offsetBy(dx: x, dy: y)
        for (dx, dy) in [(-1.5, 0), (1.5, 0), (0, -1.5), (0, 1.5)] {
            context.fill(path.offsetBy(dx: dx, dy: dy), with: .color(Color(rgb: 0x111114)))
        }
        context.fill(path, with: .color(Color(rgb: rgb)))
    }

    /// A band tears open under the flags with the blow's name on it.
    private func shout(_ context: GraphicsContext, _ cry: Fight.Cry, _ since: Double) {
        let open = min(1, since / 110) * min(1, max(0, (cry.shout.length - since) / 160)), height = 34 * open
        guard open > 0 else { return }
        let rgb = cry.shout.ink ?? fight.color(cry.team), middle = 46.0
        let band = CGRect(x: 0, y: middle - height / 2, width: Self.size.width, height: height)
        var layer = context
        layer.clip(to: Path(band))
        layer.fill(Path(band), with: .color(Color(rgb: 0x111114)))
        var streaks = Path()
        for i in 0..<16 {
            let far = (since * 0.9 + Double(i * 71)).truncatingRemainder(dividingBy: band.width + 100)
            streaks.addRect(CGRect(x: band.width - far, y: middle - 17 + Double(i * 5 % 34), width: 40 + Double(i * 37 % 60), height: 1.5))
        }
        layer.fill(streaks, with: .color(Color(rgb: rgb).opacity(0.55)))
        for y in [band.minY, band.maxY - 2] {
            layer.fill(Path(CGRect(x: 0, y: y, width: band.width, height: 2)), with: .color(Color(rgb: rgb)))
        }
        let text = cry.shout.name, pixel = PixelText.fit(text, sizes: [3.2, 2.8, 2.4, 2], width: 330)
        let slide = pow(1 - min(1, since / 200), 2) * 160
        write(text, pixel, at: CGPoint(x: Self.size.width / 2 + slide, y: middle + 3.5 * pixel),
              rgb: Raster.mix(rgb, 0xFFFFFF, 0.6), in: layer)
    }

    /// It falls into the middle, bounces, stays a moment and goes.
    private func lastRound(_ context: GraphicsContext, _ since: Double) {
        guard since < Self.roundLength else { return }
        let text = L("LAST ROUND"), pixel = PixelText.fit(text, sizes: [5, 4.5, 4, 3.5], width: 320)
        let p = since / 450, height = since < 450 ? 1 - p * p : abs(sin((since - 450) / 130)) * 0.14 * max(0, 1 - (since - 450) / 500)
        var layer = context
        layer.opacity = min(1, (Self.roundLength - since) / 400)
        write(text, pixel, at: CGPoint(x: Self.size.width / 2, y: 112 - 130 * height), rgb: 0xF0806A, in: layer)
    }
}

extension Fight.Shout {
    /// The band's colour, if it is not the team's.
    var ink: UInt32? {
        switch self {
        case .rage, .boss, .lastStand: 0xE0202A
        case .badge, .together, .bossDown: ArenaPicture.gold
        case .ultra, .clash, .level: nil
        }
    }

    /// As the arena writes it, in the dot font's capitals.
    var name: String {
        switch self {
        case .clash: L("BEAM CLASH")
        case .rage: L("RAGE")
        case .level(let tool, let level): L("\(tool.uppercased(with: Locale(identifier: "en_US"))) LEVEL \(String(level))")
        case .badge(let badge): L("BADGE: \(badge.title.uppercased(with: stringsLocale))")
        case .boss(let left): L("WEEKLY BOSS \(String(left))%")
        case .lastStand: L("LAST STAND")
        case .together: L("TEAM ATTACK")
        case .bossDown: L("BOSS DOWN")
        case .ultra(.inferno): L("INFERNO")
        case .ultra(.meteor): L("METEOR")
        case .ultra(.hyperBeam): L("HYPER BEAM")
        case .ultra(.orbitalStrike): L("ORBITAL STRIKE")
        case .ultra(.blackHole): L("BLACK HOLE")
        case .ultra(.timeStop): L("TIME STOP")
        }
    }
}
