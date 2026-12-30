import SwiftUI
import UsageCore

/// The sunken screen: a strip with each tool's points and limits, the last days' winners, the arena
/// and the period's total.
struct ArenaWell: View {
    let board: LiteBoard
    let store: LiteStore
    let prefs: LitePreferences
    let now: Date
    let still: Bool
    var rehearsal = 0.0
    /// How far the first read of the logs has come, while there is nothing to show yet.
    var reading: Double?
    let savePicture: (Data, String) -> Void
    @State private var isOn = false
    @State private var replay = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    var body: some View {
        let standings = Standings(snapshot: store.snapshot, fighters: Standings.cast(board.limits.map(\.id)), period: prefs.period, at: now)
        VStack(spacing: 0) {
            ScoreStrip(standings: standings, limits: board.limits, isBlank: reading != nil)
            ZStack(alignment: .top) {
                ArenaView(corners: standings.fighters.map { corner($0, standings) }, standings: standings, store: store, now: now,
                          still: still || reduceMotion, rehearsal: rehearsal, isShow: prefs.sampleData, replay: $replay,
                          savePicture: savePicture)
                    .id(prefs.sampleData)
                PennantRow(standings: standings, now: now) { replay += 1 }
            }
            if let reading { progress(reading) } else { total }
        }
        .frame(width: ArenaView.size.width)
        .background(Ink.well)
        .overlay { if prefs.screen != .color { Self.scanlines } }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.55)) }
        .overlay(alignment: .bottom) { shape.stroke(.white.opacity(0.07)).offset(y: 1).mask { Rectangle().padding(.top, 60) } }
        // The tube comes on as a line that opens.
        .scaleEffect(y: isOn || still || reduceMotion ? 1 : 0.02)
        .onAppear { withAnimation(.easeOut(duration: 0.24)) { isOn = true } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }

    private func corner(_ tool: String, _ standings: Standings) -> Corner {
        // While the logs are read the fighters warm up: nobody throws a blow without tokens.
        let isAwake = reading != nil || store.cast.contains(tool), windows = board.limits.first { $0.id == tool }?.windows ?? []
        let known = windows.filter { !LiteBoard.ToolLimit.isRefuted($0) }
        // An estimate can be wrong about the end, and a tool at work is not out.
        let isOut = !isAwake && known.contains { $0.source != .estimate && $0.usedPercent >= 100 }
        return Corner(tool: tool, isAwake: isAwake, agents: store.agents[tool] ?? 0, isOut: isOut,
                      isRaging: !isOut && known.contains { $0.window == "session" && $0.usedPercent >= Referee.strain },
                      hasAura: store.working.contains { $0.provider == tool && $0.runsBigModel },
                      combo: store.combo(tool), hasCrown: standings.champion == tool, hasBelt: standings.belt == tool,
                      level: store.honours.levels[tool] ?? 1, coat: prefs.coat(tool))
    }

    // MARK: The total

    private var period: Snapshot.Period? { store.snapshot?.periods[prefs.period] }
    private var money: String { Format.money(period?.cost ?? 0, in: prefs.display(fx: store.snapshot?.fx), locale: locale) }
    private var tokens: String { Format.tokens(period?.tokens.total ?? 0, locale: locale) }
    private var active: String { Format.duration(period?.activeS ?? 0, hour: L("h"), minute: L("m")) }

    private var total: some View {
        let main = prefs.measure == .cost ? money : tokens
        return HStack(spacing: 8) {
            PixelText(text: main, pixel: PixelText.fit(main, sizes: [3, 2.5, 2], width: 200))
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(prefs.measure == .cost ? L("\(tokens) tokens") : money).foregroundStyle(Ink.text)
                Text(L("\(active) active")).foregroundStyle(Ink.second)
            }
            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
            .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .help(prefs.measure == .cost ? L("at API prices") : "")
    }

    /// In place of the total until the logs are read.
    private func progress(_ share: Double) -> some View {
        HStack(spacing: 8) {
            PixelText(text: "\(Int(share * 100))%", pixel: 2.5)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                Text(L("Reading your logs")).foregroundStyle(Ink.text)
                DotBar(lit: Int(share * 20), color: Ink.sun, count: 20, pitch: 6, dot: 4)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .help(L("The first time takes about a minute."))
    }

    private var spoken: String {
        if reading != nil { return L("Reading your logs") }
        return "\(PeriodName.title(prefs.period)): \(money), " + L("\(tokens) tokens") + ", " + L("\(active) active") + "."
    }

    private static var scanlines: some View {
        Canvas { context, size in
            var path = Path()
            for y in stride(from: 0, to: size.height, by: 4) { path.addRect(CGRect(x: 0, y: y, width: size.width, height: 1.5)) }
            context.fill(path, with: .color(.black.opacity(0.28)))
        }
        .allowsHitTesting(false)
    }
}

private extension LiveSession {
    /// USD per million output tokens from which a model counts as a big one.
    static let bigModelPrice = 15.0
    var runsBigModel: Bool { (outputPrice ?? 0) >= Self.bigModelPrice }
}

/// Each tool's points beside its limits, and a line that the three pull between them.
struct ScoreStrip: View {
    let standings: Standings
    let limits: [LiteBoard.ToolLimit]
    /// Nothing is counted yet.
    var isBlank = false
    private static let width = ArenaView.size.width

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(standings.fighters.enumerated()), id: \.element) { i, tool in
                    side(tool, standings.points[i]).frame(width: Self.width / CGFloat(standings.fighters.count))
                }
            }
            .frame(height: 35)
            share
        }
        .padding(.bottom, 2)
    }

    private func side(_ tool: String, _ points: Int) -> some View {
        let limit = limits.first { $0.id == tool }, isBest = points > 0 && points == standings.points.max()
        return HStack(spacing: 5) {
            Rectangle().fill(LiteTools.color(tool)).frame(width: 5, height: 17)
            PixelText(text: isBlank ? "-" : String(points), pixel: PixelText.fit(String(points), sizes: [2.1, 1.6, 1.3], width: 41),
                      color: isBest ? Ink.sun : Ink.text)
            Spacer(minLength: 0)
            if let limit { LimitReadout(limit: limit) }
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(LiteTools.name(tool)): " + L("\(String(points)) points") + (limit.map { ", " + $0.spoken } ?? "")))
        .help(LiteTools.name(tool))
    }

    private var share: some View {
        let sum = standings.points.reduce(0, +), parts = sum > 0 ? standings.points.count { $0 > 0 } : standings.points.count
        return HStack(spacing: 2) {
            ForEach(Array(standings.fighters.enumerated()), id: \.element) { i, tool in
                let whole = Self.width - 2 * CGFloat(parts - 1)
                let part = sum > 0 ? CGFloat(standings.points[i]) / CGFloat(sum) : 1 / CGFloat(standings.fighters.count)
                if part > 0 {
                    Rectangle().fill(sum > 0 ? LiteTools.color(tool) : Ink.off).frame(width: max(part * whole, 1))
                }
            }
        }
        .frame(width: Self.width, height: 3, alignment: .leading)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// The winners of the last seven days as flags, and the time left today.
struct PennantRow: View {
    let standings: Standings
    let now: Date
    let replay: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            Button(action: replay) {
                HStack(spacing: 7) {
                    Text(L("Last 7 days"))
                    HStack(spacing: 3) { ForEach(standings.week, id: \.date) { Pennant(tool: $0.tool) } }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tooltip)
            .accessibilityLabel(tooltip)
            Spacer(minLength: 0)
            Text(L("Ends in \(left)"))
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(Ink.second)
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    /// Each day's winner, a line each.
    private var tooltip: String {
        standings.week.reversed().map { day in
            day.date.formatted(.dateTime.weekday(.wide).locale(locale)) + ": " + (day.tool.map(LiteTools.name) ?? "–")
        }.joined(separator: "\n")
    }

    private var left: String {
        let calendar = Calendar.current
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return Format.duration(Int64(end.timeIntervalSince(now)), hour: L("h"), minute: L("m"))
    }
}

/// A day's flag in its winner's colour, grey for a day without use.
struct Pennant: View {
    let tool: String?

    var body: some View {
        Canvas { context, _ in
            var path = Path()
            for (row, width) in [8.0, 6, 4, 2].enumerated() {
                path.addRect(CGRect(x: (8 - width) / 2, y: Double(row) * 2.4, width: width, height: 2.4))
            }
            context.fill(path, with: .color(tool.map(LiteTools.color) ?? Ink.off))
        }
        .frame(width: 8, height: 9.6)
    }
}
