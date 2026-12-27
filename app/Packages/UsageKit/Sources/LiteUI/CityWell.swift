import SwiftUI
import UsageCore

/// The sunken screen: the limits, the days as houses, the tools' characters on the street under
/// their limits and the period's total on the ground.
struct CityWell: View {
    let board: LiteBoard
    let store: LiteStore
    let prefs: LitePreferences
    let still: Bool
    @State private var isOn = false
    @State private var pointed: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            if !board.limits.isEmpty { LimitMeters(limits: board.limits).padding(.top, 11).padding(.bottom, 9) }
            scene
        }
        .frame(width: Self.size.width)
        .background(Ink.well)
        .overlay { if prefs.screen != .color { Self.scanlines } }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.55)) }
        .overlay(alignment: .bottom) { shape.stroke(.white.opacity(0.07)).offset(y: 1).mask { Rectangle().padding(.top, 60) } }
        // The tube comes on as a line that opens.
        .scaleEffect(y: isOn || still || reduceMotion ? 1 : 0.02)
        .onAppear { withAnimation(.easeOut(duration: 0.24)) { isOn = true } }
    }

    private var scene: some View {
        let skyline = Skyline(days: board.days)
        return ZStack(alignment: .topLeading) {
            Self.grid
            HouseRow(skyline: skyline, pointed: pointed).equatable().offset(y: Self.y(Self.skyTop))
            street.offset(y: Self.y(Self.pavement) - Stage.size.height)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .overlay(alignment: .bottom) { total.padding(.horizontal, 14).padding(.bottom, 9) }
        .contentShape(Rectangle())
        .onTapGesture { store.toss() }
        .onContinuousHover { phase in
            if case .active(let at) = phase, at.y < Self.y(Self.skyTop + Skyline.rows) {
                pointed = skyline.day(atColumn: Int(at.x / Slab.pitch))
            } else {
                pointed = nil
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    // MARK: Numbers

    private var period: Snapshot.Period? { store.snapshot?.periods[prefs.period] }
    private var currency: CurrencyDisplay { prefs.display(fx: store.snapshot?.fx) }
    private var money: String { Format.money(period?.cost ?? 0, in: currency, locale: locale) }
    private var tokens: String { Format.tokens(period?.tokens.total ?? 0, locale: locale) }
    private var active: String { Format.duration(period?.activeS ?? 0, hour: L("h"), minute: L("m")) }

    /// The period's total beside its other measure and the active time, or the day under the pointer.
    private var total: some View {
        let main = prefs.measure == .cost ? money : tokens
        let day = pointed.flatMap { board.days.indices.contains($0) ? board.days[$0] : nil }
        return HStack(alignment: .bottom, spacing: 8) {
            PixelText(text: main, pixel: PixelText.fit(main, sizes: [4.5, 4, 3.5, 3], width: 200))
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(day.map(value) ?? (prefs.measure == .cost ? L("\(tokens) tokens") : money)).foregroundStyle(Ink.text)
                Text(day.map(date) ?? L("\(active) active")).foregroundStyle(Ink.second)
            }
            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            .lineLimit(1)
        }
        .help(prefs.measure == .cost ? L("at API prices") : "")
    }

    private func value(_ day: LiteBoard.DayBar) -> String {
        prefs.measure == .cost ? Format.money(day.value, in: currency, locale: locale)
            : L("\(Format.tokens(Int64(day.value), locale: locale)) tokens")
    }

    private func date(_ day: LiteBoard.DayBar) -> String { day.date.formatted(.dateTime.month(.abbreviated).day().locale(locale)) }

    private var spoken: String {
        let head = "\(PeriodName.title(prefs.period)): \(money), " + L("\(tokens) tokens") + ", " + L("\(active) active") + "."
        guard let busiest = board.days.max(by: { $0.value < $1.value }), busiest.value > 0 else { return head }
        return head + " " + L("Busiest day: \(date(busiest)), \(value(busiest)).")
    }

    // MARK: Picture

    /// Rows of the screen's dots: one of sky, the houses, the street, its pavement and the numbers.
    private static let skyTop = 1
    private static let pavement = 21
    private static let size = CGSize(width: CGFloat(Skyline.cols) * Slab.pitch, height: 28 * Slab.pitch)
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }

    private static func y(_ row: Int) -> CGFloat { CGFloat(row) * Slab.pitch }

    /// Every dot unlit. It never changes, so a frame draws only the lit ones over it.
    private static var grid: some View {
        Canvas { context, size in
            var path = Path()
            for y in 0..<Int(size.height / Slab.pitch) {
                for x in 0..<Skyline.cols { path.addRect(dot(x, y)) }
            }
            context.fill(path, with: .color(Ink.unlit))
        }
    }

    fileprivate static func dot(_ x: Int, _ y: Int) -> CGRect {
        CGRect(x: CGFloat(x) * Slab.pitch + 1, y: CGFloat(y) * Slab.pitch + 1, width: Slab.dot, height: Slab.dot)
    }

    private static var scanlines: some View {
        Canvas { context, size in
            var path = Path()
            for y in stride(from: 0, to: size.height, by: 4) { path.addRect(CGRect(x: 0, y: y, width: size.width, height: 1.5)) }
            context.fill(path, with: .color(.black.opacity(0.28)))
        }
        .allowsHitTesting(false)
    }

    /// The tools the limits show, each under its own; before any use, the one the menu bar shows.
    private var crew: [Stage.Player] {
        let busy = Set(store.cast)
        let ids = board.limits.isEmpty ? [store.star] : board.limits.map(\.id)
        return ids.map { Stage.Player(tool: $0, isWorking: busy.contains($0)) }
    }

    @ViewBuilder private var street: some View {
        let crew = crew
        if still || reduceMotion {
            frame(crew, tick: 5, coin: nil)
        } else {
            TossClock(tossedAt: store.tossedAt, rest: crew.contains(where: \.isWorking) ? Slab.frame : Slab.restFrame) {
                frame(crew, tick: $0, coin: $1)
            }
        }
    }

    private func frame(_ crew: [Stage.Player], tick: Int, coin: Int?) -> some View {
        let stage = Stage(crew: crew, tick: tick, coin: coin)
        return Canvas { context, _ in
            var paths: [UInt32: Path] = [:]
            stage.eachDot { x, y, rgb in
                paths[rgb, default: Path()].addRect(CGRect(x: CGFloat(x) * Stage.pitch + 0.5, y: CGFloat(y) * Stage.pitch + 0.5,
                                                           width: Stage.pitch - 0.7, height: Stage.pitch - 0.7))
            }
            for (rgb, path) in paths { context.fill(path, with: .color(Color(rgb: rgb))) }
            // Paving that runs past while someone works.
            var paving = Path()
            let shift = crew.contains(where: \.isWorking) ? tick : 0
            for x in 0..<Skyline.cols where wrap(x + shift, 8) != 0 {
                paving.addRect(Self.dot(x, 0).offsetBy(dx: 0, dy: Stage.size.height))
            }
            context.fill(paving, with: .color(Color(rgb: 0x6A6D72)))
        }
        .frame(width: Stage.size.width, height: Stage.size.height + Slab.pitch)
    }
}

/// The houses. They change with the numbers, not with the characters' frames.
private struct HouseRow: View, Equatable {
    let skyline: Skyline
    /// The day under the pointer; the others fade.
    let pointed: Int?

    var body: some View {
        Canvas { context, _ in
            for (day, house) in skyline.houses.enumerated() {
                context.opacity = pointed == nil || pointed == day ? 1 : 0.35
                for dot in house { context.fill(Path(CityWell.dot(dot.x, dot.y)), with: .color(color(dot.ink))) }
            }
        }
        .frame(width: CGFloat(Skyline.cols) * Slab.pitch, height: CGFloat(Skyline.rows) * Slab.pitch)
    }

    private func color(_ ink: Skyline.Ink) -> Color {
        switch ink {
        case .wall: Color(rgb: 0x3A3C42)
        case .roof: Color(rgb: 0x5E6166)
        case .today: Ink.sun
        case .window(let tool): LiteTools.color(tool)
        }
    }
}

/// Counts the stage's frames: at `rest` seconds each, and faster while a coin is in the air.
private struct TossClock<Content: View>: View {
    let tossedAt: Date?
    let rest: Double
    @ViewBuilder let content: (_ tick: Int, _ coin: Int?) -> Content
    @State private var isTossing = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: isTossing ? Slab.frame : rest)) { context in
            let since = tossedAt.map { Int(context.date.timeIntervalSince($0) / Slab.frame) }
            let coin = since.flatMap { (0..<Stage.coinFrames).contains($0) ? $0 : nil }
            content(Int(context.date.timeIntervalSinceReferenceDate / rest) % 100_000, coin)
        }
        .task(id: tossedAt) {
            guard let tossedAt, Date.now.timeIntervalSince(tossedAt) < 1 else { return }
            isTossing = true
            try? await Task.sleep(for: .seconds(Slab.frame * Double(Stage.coinFrames + 1)))
            isTossing = false
        }
    }
}
