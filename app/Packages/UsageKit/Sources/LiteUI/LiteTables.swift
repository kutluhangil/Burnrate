import SwiftUI
import UsageCore

/// The last six clock hours: a label, the hour's weather and its value.
struct HoursRow: View {
    let slots: [LiteBoard.Slot]
    let prefs: LitePreferences
    let currency: CurrencyDisplay
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(slots) { slot in
                let value = ShortNumber.text(slot.value, measure: prefs.measure, currency: currency, locale: locale)
                let label = slot.isNow ? L("Now") : slot.start.formatted(.dateTime.hour().locale(locale))
                VStack(spacing: 6) {
                    Text(label).engraved().fixedSize()
                    GlyphView(glyph: slot.weather.glyph(hour: Double(slot.hour)))
                    PixelText(text: value, pixel: PixelText.fit(value, sizes: [2.5, 2, 1.5], width: 56),
                              color: slot.value > 0 ? Ink.text : Ink.engraved)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("\(label): \(value), \(slot.weather.word)"))
            }
        }
        .frame(height: 62)
    }
}

/// Seven days on one scale, each bar split by tool; the white dot is where today stands.
struct WeekTable: View {
    let board: LiteBoard
    let prefs: LitePreferences
    let currency: CurrencyDisplay
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: Columns.gap) {
                Text(L("7 days")).engraved().frame(width: Columns.name + Columns.gap + Columns.glyph, alignment: .leading)
                Text(L("Time")).engraved().frame(width: Columns.time, alignment: .trailing)
                HStack(spacing: 0) {
                    Text(verbatim: "0")
                    Spacer()
                    Text(short(board.scaleMax / 2))
                    Spacer()
                    Text(short(board.scaleMax))
                }
                .readout()
                .frame(width: DotBar.width(LiteBoard.barDots))
                Text(prefs.measure == .cost ? L("Cost") : L("Tokens")).engraved().frame(maxWidth: .infinity, alignment: .trailing)
            }
            .accessibilityHidden(true)
            ForEach(board.days) { row($0) }
            legend
        }
        .padding(.horizontal, Slab.inset)
    }

    private func row(_ day: LiteBoard.DayRow) -> some View {
        let name = day.isToday ? L("Today") : day.date.formatted(.dateTime.weekday(.abbreviated).locale(locale))
        let time = Format.duration(day.activeS, hour: L("h"), minute: L("m"))
        return HStack(spacing: Columns.gap) {
            Text(name).font(.system(size: 12.5, weight: day.isToday ? .bold : .medium)).foregroundStyle(Ink.text)
                .lineLimit(1).minimumScaleFactor(0.8).frame(width: Columns.name, alignment: .leading)
            GlyphView(glyph: day.weather.glyph(hour: 12), size: Columns.glyph)
            Text(time).font(.system(size: 11).monospacedDigit()).foregroundStyle(Ink.second)
                .lineLimit(1).minimumScaleFactor(0.75).frame(width: Columns.time, alignment: .trailing)
            DotBar(runs: LiteBoard.dots(day, scaleMax: board.scaleMax).map { (LiteTools.color($0.id), $0.dots) }, marksTip: day.isToday)
            Text(short(day.value)).font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(day.value > 0 ? Ink.text : Ink.engraved).lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("\(name): \(short(day.value)), active \(time), \(day.weather.word)"))
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach(board.tools, id: \.self) { id in
                HStack(spacing: 5) {
                    Rectangle().fill(LiteTools.color(id)).frame(width: Slab.dot, height: Slab.dot)
                    Text(LiteTools.name(id)).font(.system(size: 10.5)).foregroundStyle(Ink.second)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func short(_ value: Double) -> String {
        ShortNumber.text(value, measure: prefs.measure, currency: currency, locale: locale)
    }
}

private enum Columns {
    static let gap: CGFloat = 8
    static let name: CGFloat = 46
    static let glyph: CGFloat = 14
    static let time: CGFloat = 52
}

/// Subscription limits the tools wrote into their own logs.
struct LimitRows: View {
    let cards: [LimitCard]
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 6) {
            Text(L("Limits")).engraved().frame(maxWidth: .infinity, alignment: .leading)
            ForEach(cards) { card in
                let percent = (card.usedPercent / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale))
                HStack(spacing: Columns.gap) {
                    Text(verbatim: "\(LiteTools.name(card.provider)) · \(window(card))").font(.system(size: 11.5)).foregroundStyle(Ink.text)
                        .lineLimit(1).truncationMode(.middle)
                        .frame(width: Columns.name + Columns.glyph + Columns.time + Columns.gap * 2, alignment: .leading)
                    DotBar(runs: [(LiteTools.color(card.provider),
                                   min(Int((card.usedPercent / 100 * Double(LiteBoard.barDots)).rounded()), LiteBoard.barDots))])
                    Text(percent).font(.system(size: 12.5, weight: .semibold).monospacedDigit()).foregroundStyle(Ink.text)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .help(card.resetsAt.map { L("Resets \($0.formatted(.dateTime.month().day().hour().minute().locale(locale)))") } ?? "")
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Slab.inset)
    }

    private func window(_ card: LimitCard) -> String {
        switch card.window {
        case "session": L("5 hours")
        case "weekly": L("7 days")
        case "monthly": L("Month")
        default: card.label
        }
    }
}
