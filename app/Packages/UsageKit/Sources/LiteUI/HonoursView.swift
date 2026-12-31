import SwiftUI
import UsageCore

/// The levels, the coats they open and the badges.
public struct HonoursView: View {
    let store: LiteStore
    let prefs: LitePreferences

    /// Another time than now, for a picture.
    private let clock: Date?

    public init(store: LiteStore, prefs: LitePreferences) { self.init(store: store, prefs: prefs, clock: nil) }

    init(store: LiteStore, prefs: LitePreferences, clock: Date?) {
        self.store = store
        self.prefs = prefs
        self.clock = clock
    }

    public var body: some View {
        let honours = store.honours
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Levels and badges")).font(.system(size: 19, weight: .bold)).foregroundStyle(Ink.text)
            VStack(spacing: 8) {
                ForEach(tools(honours), id: \.self) { tool in
                    LevelRow(tool: tool, level: honours.levels[tool] ?? 1, tokens: tokens(tool), prefs: prefs)
                }
            }
            Text(L("Every token counts towards a level. Levels bring belts, and level 10, 25 and 50 a new coat."))
                .font(.system(size: 11)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
            if let boss = store.boss(at: clock ?? .now) { BossRow(boss: boss) }
            Rule()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4), spacing: 12) {
                ForEach(Badge.allCases, id: \.self) { BadgeCell(badge: $0, isEarned: honours.badges.contains($0)) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 34)
        .padding(.bottom, 22)
        .frame(width: 480)
        .background(LinearGradient(colors: [Color(white: 0.185), Color(white: 0.125)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }

    /// The arena's three, and whoever else has a level.
    private func tools(_ honours: Honours) -> [String] {
        LiteTools.providers.filter { Standings.corners.contains($0) || honours.levels[$0] != nil }
    }

    private func tokens(_ tool: String) -> Int64 {
        store.snapshot?.periods["all"]?.byProvider.first { $0.id == tool }?.tokens.total ?? 0
    }
}

/// A tool with its level, the way to the next one and its coats.
private struct LevelRow: View {
    let tool: String
    let level: Int
    let tokens: Int64
    let prefs: LitePreferences
    @Environment(\.locale) private var locale
    private static let dots = 18

    var body: some View {
        let character = ToolCharacter.of(tool), coat = prefs.coat(tool), rank = Rank.of(level)
        HStack(spacing: 14) {
            PixelArtView(art: character.working(1), inks: character.inks(coat), pixel: 3.5)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text(verbatim: LiteTools.name(tool)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
                    if let rank {
                        BeltView(rank: rank)
                        Text(rank.title).font(.system(size: 11)).foregroundStyle(Ink.second)
                    }
                }
                DotBar(lit: Int(progress * Double(Self.dots)), color: LiteTools.color(tool), count: Self.dots, pitch: 7, dot: 5)
                Text(way).font(.system(size: 11).monospacedDigit()).foregroundStyle(Ink.second)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 9) {
                PixelText(text: String(level), pixel: 3)
                HStack(spacing: 5) { ForEach(Coat.allCases, id: \.self) { swatch($0, isWorn: $0 == coat) } }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .well()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: LiteTools.name(tool) + ", " + L("level \(String(level))")))
    }

    /// Old logs may be gone while the level stays; then the way starts at its beginning.
    private var progress: Double { Level.of(tokens) < level ? 0 : Level.progress(tokens) }

    private var way: String {
        guard level < Level.highest else { return L("The highest level") }
        let left = max(Level.tokens(for: level + 1) - tokens, 0)
        return L("\(Format.tokens(left, locale: locale)) tokens to level \(String(level + 1))")
    }

    private func swatch(_ coat: Coat, isWorn: Bool) -> some View {
        let isOpen = level >= coat.level, name = isOpen ? coat.title : L("\(coat.title): from level \(String(coat.level))")
        return Button { prefs.coats[tool] = coat == .own ? nil : coat.rawValue } label: {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(fill(coat)).opacity(isOpen ? 1 : 0.25)
                .overlay { if !isOpen { Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(Ink.text) } }
                .frame(width: 18, height: 18)
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(isWorn ? Ink.text : .clear, lineWidth: 1.5).padding(-2.5)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOpen)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isWorn ? .isSelected : [])
    }

    private func fill(_ coat: Coat) -> AnyShapeStyle {
        guard coat == .prism else { return AnyShapeStyle(Color(rgb: coat.dye()?.color ?? ToolCharacter.of(tool).color)) }
        let colors = stride(from: 0, to: 96, by: 16).compactMap { Coat.prism.dye($0)?.color }.map(Color.init(rgb:))
        return AnyShapeStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

/// The week's boss: its face, what is left of it and how the goal stands.
private struct BossRow: View {
    let boss: WeekBoss
    @Environment(\.locale) private var locale
    private static let dots = 40

    var body: some View {
        let figure = BossFigure.of(boss.kind)
        HStack(spacing: 14) {
            PixelArtView(art: figure.face, inks: figure.colors, pixel: 1.9, gap: 0.2)
                .opacity(boss.isBeaten ? 0.35 : 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(L("Weekly boss: \(boss.kind.title)")).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
                DotBar(lit: boss.isBeaten ? 0 : max(1, Int(boss.health * Double(Self.dots))), color: Color(rgb: 0xE0564A), count: Self.dots,
                       pitch: 7, dot: 5)
                Text(state).font(.system(size: 11).monospacedDigit()).foregroundStyle(Ink.second)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .well()
        .help(L("All tools fight it together. Its size is what you used in an average week."))
        .accessibilityElement(children: .combine)
    }

    private var state: String {
        guard !boss.isBeaten else { return L("Beaten. The next one comes on Monday.") }
        return L("\(Format.tokens(boss.dealt, locale: locale)) of \(Format.tokens(boss.goal, locale: locale)) tokens this week")
    }
}

/// A tied belt in dots.
private struct BeltView: View {
    let rank: Rank

    var body: some View {
        let end = rank == .black ? "Y" : "B"
        PixelArtView(art: PixelArt(rows: ["BBBBABBBB", "BBBAAABBB", "...B.B...", "..\(end)...\(end).."]),
                     inks: PixelArt.inks.merging(["B": rank == .black ? 0x3A3A40 : rank.color,
                                                  "A": Raster.mix(rank.color, 0xFFFFFF, 0.4)]) { $1 }, pixel: 2)
    }
}

private struct BadgeCell: View {
    let badge: Badge
    let isEarned: Bool

    var body: some View {
        VStack(spacing: 5) {
            PixelArtView(art: badge.art, pixel: 3.4)
                .grayscale(isEarned ? 0 : 1).opacity(isEarned ? 1 : 0.28)
                .frame(width: 60, height: 50)
                .well(radius: 10)
            Text(badge.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(isEarned ? Ink.text : Ink.second)
            Text(badge.task).font(.system(size: 10)).foregroundStyle(Ink.second).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isEarned ? L("Earned") : L("Not yet"))
    }
}
