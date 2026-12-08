import SwiftUI
import UsageCore

/// The panel's top line: the Burnrate wordmark and, on the right, a tiny editor that types code
/// while an AI works (the moon and "Idle" otherwise).
struct PanelHeader: View {
    let working: LiveSession?

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Burnrate")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.brand)
                Group {
                    if let working {
                        Text(verbatim: Theme.providerName(working.provider) + " · " + working.project)
                    } else {
                        Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    }
                }
                .font(Theme.small)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .contentTransition(.opacity)
            }
            Spacer(minLength: 6)
            if working != nil {
                CodingPill().transition(.blurReplace)
            } else {
                IdlePill().transition(.blurReplace)
            }
        }
        .padding(.horizontal, 4)
        .animation(.smooth(duration: 0.35), value: working?.id)
    }
}

private struct IdlePill: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "moon.stars.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.lilac)
            Text(L("Idle")).font(Theme.chip).foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(.black.opacity(0.22)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
    }
}

/// A two-line editor that types a loop of made-up code with a blinking cursor. No prompt text is
/// read: it only shows that something is being written.
struct CodingPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion)) { context in
            let frame = CodeLoop.frame(at: reduceMotion ? CodeLoop.stillTime : context.date.timeIntervalSinceReferenceDate)
            HStack(spacing: 7) {
                VStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill([Theme.neonPink, Theme.sunset, Theme.aqua][i]).frame(width: 4, height: 4)
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    CodeLoop.text(frame.previous, upTo: .max).opacity(0.45)
                    HStack(spacing: 0) {
                        CodeLoop.text(frame.current, upTo: frame.typed)
                        Rectangle()
                            .fill(Theme.aqua)
                            .frame(width: 4.5, height: 9)
                            .opacity(frame.cursorOn ? 1 : 0)
                            .shadow(color: Theme.aqua.opacity(0.8), radius: 3)
                    }
                }
                .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                .frame(width: 112, alignment: .leading)
                .clipped()
            }
            .padding(.leading, 8)
            .padding(.trailing, 6)
            .frame(height: 30)
            .background(Capsule().fill(.black.opacity(0.32)))
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [Theme.neonPink.opacity(0.7), Theme.aqua.opacity(0.5)],
                                                           startPoint: .leading, endPoint: .trailing), lineWidth: 0.8))
            .shadow(color: Theme.neonPink.opacity(0.35), radius: 8)
        }
        .accessibilityLabel(L("Working"))
    }
}

/// The made-up code the pill types, as coloured pieces per line.
enum CodeLoop {
    struct Piece {
        let text: String
        let color: Color
    }

    struct Frame {
        let previous: [Piece]
        let current: [Piece]
        let typed: Int
        let cursorOn: Bool
    }

    static let lines: [[Piece]] = [
        [p("func ", Theme.neonPink), p("burn", Theme.lilac), p("(tokens) {", Theme.ink)],
        [p("  let ", Theme.neonPink), p("rate", Theme.lilac), p(" = spend / hr", Theme.ink)],
        [p("  if ", Theme.neonPink), p("rate", Theme.lilac), p(" > ", Theme.ink), p("limit", Theme.aqua), p(" {", Theme.ink)],
        [p("    glow", Theme.pastelYellow), p("(.", Theme.ink), p("neon", Theme.aqua), p(")", Theme.ink)],
        [p("  }", Theme.ink)],
        [p("  return ", Theme.neonPink), p("rate", Theme.lilac)],
        [p("}", Theme.ink)],
        [p("// vice city nights", Theme.tertiary)],
    ]

    static let charsPerSecond = 18.0
    static let linePause = 0.35
    /// A moment where a line is half typed, for Reduce Motion.
    static let stillTime = 0.9

    private static func p(_ text: String, _ color: Color) -> Piece { Piece(text: text, color: color) }

    private static func length(_ line: [Piece]) -> Int { line.reduce(0) { $0 + $1.text.count } }

    private static let durations = lines.map { Double(length($0)) / charsPerSecond + linePause }
    private static let cycle = durations.reduce(0, +)

    static func frame(at time: TimeInterval) -> Frame {
        var t = time.truncatingRemainder(dividingBy: cycle)
        var index = 0
        while t >= durations[index] {
            t -= durations[index]
            index = (index + 1) % lines.count
        }
        let typed = min(length(lines[index]), Int(t * charsPerSecond))
        let previous = lines[(index + lines.count - 1) % lines.count]
        return Frame(previous: previous, current: lines[index], typed: typed,
                     cursorOn: Int(time * 2.4).isMultiple(of: 2) || typed < length(lines[index]))
    }

    /// The first `count` characters of a line as one coloured Text.
    static func text(_ line: [Piece], upTo count: Int) -> Text {
        var left = count
        var result = Text(verbatim: "")
        for piece in line where left > 0 {
            let part = String(piece.text.prefix(left))
            left -= part.count
            result = Text("\(result)\(Text(verbatim: part).foregroundStyle(piece.color))")
        }
        return result
    }
}
