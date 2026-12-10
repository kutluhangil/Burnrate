import SwiftUI
import UsageCore

/// A line the header's terminal types: a prompt and the text after it.
struct TermLine: Equatable {
    var prompt: String
    var text: String
    var color: Color = Dot.ink
}

/// A tiny terminal between the title and the status pill: it types the panel's own numbers one line
/// at a time, the last line dimmed above, with a blinking block cursor. Built only from what the
/// panel already shows; nothing of any prompt or reply is read. Still under Reduce Motion.
struct TerminalPill: View {
    let lines: [TermLine]
    let cursor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let charsPerSecond = 16.0
    static let linePause = 1.1

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / Self.charsPerSecond, paused: reduceMotion)) { context in
            let frame = Self.frame(lines, at: reduceMotion ? 2.5 : context.date.timeIntervalSinceReferenceDate)
            VStack(alignment: .leading, spacing: 1) {
                line(frame.previous, upTo: .max).opacity(0.4)
                HStack(spacing: 0) {
                    line(frame.current, upTo: frame.typed)
                    Rectangle()
                        .fill(cursor)
                        .frame(width: 4.5, height: 9)
                        .opacity(frame.cursorOn ? 1 : 0)
                        .shadow(color: cursor.opacity(0.8), radius: 2.5)
                        .padding(.leading, 1)
                }
            }
            .font(.system(size: 8.5, weight: .medium, design: .monospaced))
            .lineLimit(1)
            .frame(width: 96, alignment: .leading)
            .clipped()
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(Dot.glass, in: .capsule)
        .overlay(Capsule().strokeBorder(Dot.hairline, lineWidth: 0.5))
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }

    private func line(_ line: TermLine?, upTo count: Int) -> Text {
        guard let line else { return Text(verbatim: " ") }
        let prompt = String(line.prompt.prefix(count))
        let text = String(line.text.prefix(max(count - line.prompt.count, 0)))
        return Text("\(Text(verbatim: prompt).foregroundStyle(Dot.orange))\(Text(verbatim: text).foregroundStyle(line.color))")
    }

    struct Frame {
        var previous: TermLine?
        var current: TermLine?
        var typed: Int
        var cursorOn: Bool
    }

    /// Which line is being typed at `time`, how far, and whether the cursor shows.
    static func frame(_ lines: [TermLine], at time: TimeInterval) -> Frame {
        guard !lines.isEmpty else { return Frame(typed: 0, cursorOn: Int(time * 2).isMultiple(of: 2)) }
        let durations = lines.map { Double($0.prompt.count + $0.text.count) / charsPerSecond + linePause }
        var t = time.truncatingRemainder(dividingBy: durations.reduce(0, +))
        var index = 0
        while t >= durations[index] {
            t -= durations[index]
            index += 1
        }
        let length = lines[index].prompt.count + lines[index].text.count
        let typed = min(length, Int(t * charsPerSecond))
        return Frame(previous: lines[(index + lines.count - 1) % lines.count], current: lines[index], typed: typed,
                     cursorOn: typed < length || Int(time * 2.4).isMultiple(of: 2))
    }

    /// The panel's numbers as terminal lines, each short enough for the pill: today's cost and tokens,
    /// each tool's tightest limit, and who is working.
    static func lines(snapshot: Snapshot?, cards: [LimitCard], working: LiveSession?, currency: CurrencyDisplay) -> [TermLine] {
        var lines = [TermLine(prompt: "$ ", text: "burnrate")]
        if let today = snapshot?.periods["today"] {
            lines.append(TermLine(prompt: "› ", text: L("today") + " ~" + Format.money(today.cost, in: currency), color: Dot.lime))
            lines.append(TermLine(prompt: "› ", text: L("tokens") + " " + Format.tokens(today.tokens.total), color: Dot.ink))
        }
        for group in LimitsSection.byProvider(cards) {
            guard let tight = LimitBoard.tightest(group.cards) else { continue }
            lines.append(TermLine(prompt: "› ", text: "\(group.provider) \(LimitText.percent(tight))",
                                  color: Theme.providerColor(group.provider)))
        }
        if let working {
            lines.append(TermLine(prompt: "› ", text: "\(working.provider) " + L("working"), color: Theme.providerColor(working.provider)))
        }
        return lines
    }
}
