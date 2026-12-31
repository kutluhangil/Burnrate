import SwiftUI
import UniformTypeIdentifiers
import UsageCore

/// The week in one picture: who won it, day by day, the hardest blow and what it all cost.
struct WeekCard: View {
    static let size = CGSize(width: 540, height: 675)
    private static let margin: CGFloat = 32

    let report: WeekReport
    let currency: CurrencyDisplay
    let showsCost: Bool
    private let scene: CGImage?
    @Environment(\.locale) private var locale

    init(report: WeekReport, currency: CurrencyDisplay, showsCost: Bool) {
        self.report = report
        self.currency = currency
        self.showsCost = showsCost
        scene = Self.scene(report)
    }

    /// The winner with the belt, the others at its feet.
    private static func scene(_ report: WeekReport) -> CGImage? {
        guard let winner = report.winner?.tool else { return nil }
        let fight = Fight(seed: 11)
        let corners = Standings.cast(report.sides.map(\.tool)).map {
            Corner(tool: $0, isAwake: true, hasBelt: $0 == winner && !report.isOpen)
        }
        fight.update(corners: corners, leader: nil, lava: 0)
        fight.celebrate(team: corners.firstIndex { $0.tool == winner })
        for _ in 0..<250 where fight.rings.count < 3 { fight.step(40) }
        return ArenaPicture(place: ArenaPlace(ground: ArenaPlace(at: report.monday).ground, light: .moon)).frame(of: fight).image()
    }

    var body: some View {
        VStack(spacing: 0) {
            head.frame(height: 142)
            if let scene {
                // Its sky is empty, so the picture is cut to the lower part.
                Color.clear.overlay(alignment: .bottom) {
                    Image(decorative: scene, scale: 1).interpolation(.none).resizable()
                        .frame(width: CGFloat(Raster.columns) * 4.4, height: CGFloat(Raster.rows) * 4.4)
                }
                .frame(height: 226).clipped()
            }
            days.frame(height: 74)
            VStack(spacing: 9) { ForEach(report.sides.prefix(3), id: \.tool, content: line) }.frame(height: 88)
            Rule().padding(.horizontal, Self.margin)
            foot.frame(maxHeight: .infinity)
        }
        .foregroundStyle(Ink.text)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Ink.well)
    }

    private var head: some View {
        let tool = report.winner?.tool ?? "", name = LiteTools.shortName(tool).uppercased(with: Locale(identifier: "en_US"))
        return VStack(spacing: 12) {
            Text(range).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.second)
            PixelText(text: name, pixel: PixelText.fit(name, sizes: [7, 6, 5], width: Self.size.width - 2 * Self.margin),
                      color: LiteTools.color(tool))
            Text(verdict).font(.system(size: 17, weight: .semibold))
        }
    }

    private var range: String {
        (report.monday..<report.sunday).formatted(.interval.day().month(.wide).year().locale(locale))
    }

    private var verdict: String {
        let days = report.winner?.days ?? 0
        if report.isOpen { return days == 1 ? L("leads the week with 1 day") : L("leads the week with \(String(days)) days") }
        return days == 1 ? L("won the week with 1 day") : L("won the week with \(String(days)) days")
    }

    /// Monday to Sunday, each with its winner's flag.
    private var days: some View {
        HStack(spacing: 0) {
            ForEach(report.days, id: \.date) { day in
                VStack(spacing: 7) {
                    Pennant(tool: day.tool).scaleEffect(2).frame(width: 16, height: 20)
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))).font(.system(size: 12))
                        .foregroundStyle(Ink.second)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Self.margin - 12)
    }

    private func line(_ side: WeekReport.Side) -> some View {
        HStack(spacing: 10) {
            Rectangle().fill(LiteTools.color(side.tool)).frame(width: 6, height: 17)
            Text(verbatim: LiteTools.name(side.tool)).fontWeight(.semibold)
            Spacer()
            Text(L("\(Format.tokens(side.tokens, locale: locale)) tokens")).foregroundStyle(Ink.second)
            if showsCost { Text(money(side.cost)).fontWeight(.semibold).frame(width: 92, alignment: .trailing) }
        }
        .font(.system(size: 15).monospacedDigit())
        .padding(.horizontal, Self.margin)
    }

    private var foot: some View {
        let total = showsCost ? money(report.cost) : Format.tokens(report.tokens, locale: locale)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 8) {
                PixelText(text: total, pixel: PixelText.fit(total, sizes: [5, 4, 3.5], width: 250))
                Text(showsCost ? L("\(Format.tokens(report.tokens, locale: locale)) tokens at API prices") : L("tokens in all"))
                    .foregroundStyle(Ink.second)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                if let blow = report.hardest {
                    Text(L("Hardest blow: \(Format.tokens(blow.value, locale: locale)), \(LiteTools.shortName(blow.tool))"))
                }
                Text(report.boss.isBeaten ? L("Weekly boss beaten") : L("Weekly boss: \(String(report.boss.percent))% left"))
                HStack(spacing: 7) {
                    PixelArtView(art: .mark, pixel: 2.4, gap: 0.4)
                    Text(verbatim: "Burnrate Lite").fontWeight(.semibold)
                }
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, Self.margin)
    }

    private func money(_ usd: Double) -> String { Format.money(usd, in: currency, locale: locale) }

    @MainActor func picture(_ locale: Locale) -> Data? {
        let renderer = ImageRenderer(content: environment(\.locale, locale).environment(\.colorScheme, .dark))
        renderer.scale = 2
        renderer.isOpaque = true
        return renderer.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}

/// The card's window: last week or this one, to share, copy or save.
public struct WeekView: View {
    let store: LiteStore
    let prefs: LitePreferences
    let savePicture: (Data, String) -> Void
    @State private var back = 1
    @State private var showsCost = true
    @State private var hasCopied = false
    @Environment(\.locale) private var locale
    private static let scale = 0.62

    public init(store: LiteStore, prefs: LitePreferences, savePicture: @escaping (Data, String) -> Void) {
        self.store = store
        self.prefs = prefs
        self.savePicture = savePicture
        _back = State(initialValue: store.week(back: 1) == nil ? 0 : 1)
    }

    public var body: some View {
        let card = store.week(back: back).map {
            WeekCard(report: $0, currency: prefs.display(fx: store.snapshot?.fx), showsCost: showsCost)
        }
        VStack(spacing: 16) {
            Picker(L("Week"), selection: $back) {
                Text(L("Last week")).tag(1)
                Text(L("This week")).tag(0)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            preview(card)
            HStack(spacing: 8) {
                Toggle(L("Show the cost"), isOn: $showsCost).toggleStyle(.checkbox)
                Spacer()
                if let card { buttons(card) }
            }
            .font(.system(size: 12))
        }
        .padding(.horizontal, 24)
        .padding(.top, 34)
        .padding(.bottom, 20)
        .frame(width: 460)
        .background(LinearGradient(colors: [Color(white: 0.185), Color(white: 0.125)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
        .onChange(of: back) { hasCopied = false }
        .onChange(of: showsCost) { hasCopied = false }
    }

    private func preview(_ card: WeekCard?) -> some View {
        let size = CGSize(width: WeekCard.size.width * Self.scale, height: WeekCard.size.height * Self.scale)
        return Group {
            if let card {
                card.scaleEffect(Self.scale)
            } else {
                Text(L("Nothing was used in that week.")).font(.system(size: 12.5)).foregroundStyle(Ink.second)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Ink.well)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder private func buttons(_ card: WeekCard) -> some View {
        Button(hasCopied ? L("Copied") : L("Copy")) {
            guard let data = card.picture(locale) else { return }
            NSPasteboard.general.clearContents()
            hasCopied = NSPasteboard.general.setData(data, forType: .png)
        }
        .buttonStyle(SlabButton())
        Button(L("Save…")) { if let data = card.picture(locale) { savePicture(data, name(card)) } }.buttonStyle(SlabButton())
        ShareLink(item: SharedCard(card: card, locale: locale, name: name(card)), preview: SharePreview(L("Week's card"))) {
            Text(L("Share…"))
        }
        .buttonStyle(SlabButton(prominent: true))
    }

    private func name(_ card: WeekCard) -> String { "Burnrate \(LiteBoard.key(card.report.monday, .current)).png" }
}

/// The card as a picture, drawn when it is asked for.
private struct SharedCard: Transferable {
    let card: WeekCard
    let locale: Locale
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { shared in
            guard let data = await shared.card.picture(shared.locale) else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName(\.name)
    }
}
