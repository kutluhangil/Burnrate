import SwiftUI
import UsageCore

/// The sunken screen: the tools' characters at work, the arcade line over them and the period's
/// total on the ground.
struct StageWell: View {
    let score: Score
    let store: LiteStore
    let prefs: LitePreferences
    let still: Bool
    @State private var isOn = false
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
            stage
            HStack(alignment: .bottom, spacing: 8) {
                PixelText(text: total, pixel: PixelText.fit(total, sizes: [5, 4.5, 4, 3.5, 3], width: 200))
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(prefs.measure == .cost ? L("at API prices") : L("tokens")).readout()
                    Text(other(period, currency)).font(.system(size: 11.5, weight: .semibold).monospacedDigit()).foregroundStyle(Ink.text)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            if prefs.screen != .color { Self.scanlines }
        }
        .overlay(alignment: .top) { ArcadeLine(score: score, prefs: prefs, currency: currency).padding(.horizontal, 14).padding(.top, 9) }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Ink.well)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.55)) }
        .overlay(alignment: .bottom) { shape.stroke(.white.opacity(0.07)).offset(y: 1).mask { Rectangle().padding(.top, 60) } }
        // The tube comes on as a line that opens.
        .scaleEffect(y: isOn || still || reduceMotion ? 1 : 0.02)
        .onAppear { withAnimation(.easeOut(duration: 0.24)) { isOn = true } }
        .contentShape(shape)
        .onTapGesture { store.toss() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(PeriodName.title(prefs.period)): \(total). \(other(period, currency)).")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }
    private static let size = CGSize(width: CGFloat(Stage.cols) * Slab.pitch, height: CGFloat(Stage.rows) * Slab.pitch)

    private static func dot(_ x: Int, _ y: Int) -> CGRect {
        CGRect(x: CGFloat(x) * Slab.pitch + 1, y: CGFloat(y) * Slab.pitch + 1, width: Slab.dot, height: Slab.dot)
    }

    /// Every dot unlit. It never changes, so a frame draws only the lit ones over it.
    private static var grid: some View {
        Canvas { context, _ in
            var path = Path()
            for y in 0..<Stage.rows {
                for x in 0..<Stage.cols { path.addRect(dot(x, y)) }
            }
            context.fill(path, with: .color(Ink.unlit))
        }
    }

    private static var scanlines: some View {
        Canvas { context, size in
            var path = Path()
            for y in stride(from: 0, to: size.height, by: 4) { path.addRect(CGRect(x: 0, y: y, width: size.width, height: 1.5)) }
            context.fill(path, with: .color(.black.opacity(0.28)))
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var stage: some View {
        if still || reduceMotion {
            frame(tick: 5, coin: nil)
        } else if store.cast.isEmpty {
            TossClock(tossedAt: store.tossedAt, rest: Slab.restFrame) { frame(tick: $0, coin: $1) }
        } else {
            TossClock(tossedAt: store.tossedAt, rest: Slab.frame) { frame(tick: $0, coin: $1) }
        }
    }

    private func frame(tick: Int, coin: Int?) -> some View {
        let stage = Stage(cast: store.cast, resting: store.star, tick: tick, coin: coin)
        return Canvas { context, _ in
            var paths: [UInt32: Path] = [:]
            for y in 0..<Stage.rows {
                for x in 0..<Stage.cols {
                    if let rgb = stage[x, y] { paths[rgb, default: Path()].addRect(Self.dot(x, y)) }
                }
            }
            for (rgb, path) in paths { context.fill(path, with: .color(Color(rgb: rgb))) }
        }
    }

    /// The other measure.
    private func other(_ period: Snapshot.Period?, _ currency: CurrencyDisplay) -> String {
        guard let period else { return "" }
        return prefs.measure == .cost
            ? L("\(Format.tokens(period.tokens.total, locale: locale)) tokens")
            : Format.money(period.cost, in: currency, locale: locale)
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

/// "HI $395 · 8 DAYS · LV 56", as on a cabinet.
private struct ArcadeLine: View {
    let score: Score
    let prefs: LitePreferences
    let currency: CurrencyDisplay
    @Environment(\.locale) private var locale

    var body: some View {
        let best = ShortNumber.text(score.best, measure: prefs.measure, currency: currency, locale: locale)
        HStack(spacing: 0) {
            item(L("BEST"), best, help: L("Your busiest day"))
            Spacer()
            item(L("STREAK"), String(score.streak), help: L("Days in a row with usage"))
            Spacer()
            item(L("LEVEL"), String(score.level), help: L("Grows with every token in your logs"))
        }
    }

    private func item(_ name: String, _ value: String, help: String) -> some View {
        HStack(spacing: 6) {
            PixelText(text: name, pixel: 1.5, color: Ink.engraved)
            PixelText(text: value, pixel: 1.5, color: Ink.sun)
        }
        .help(help)
    }
}
