import SwiftUI
import Testing
@testable import UsageUI

@MainActor
struct AnimationScheduleTests {
    private let lines = [TermLine(prompt: "$ ", text: "burnrate"), TermLine(prompt: "› ", text: "claude 60%")]

    private func same(_ a: TerminalPill.Frame, _ b: TerminalPill.Frame) -> Bool {
        a.current == b.current && a.previous == b.previous && a.typed == b.typed && a.cursorOn == b.cursorOn
    }

    /// The terminal is redrawn only at `nextChange`, so nothing may change before it, and it must
    /// not wait past a change either.
    @Test func terminalRedrawsExactlyWhenItsFrameChanges() {
        var time = 800_000_000.0
        for _ in 0..<400 {
            let next = TerminalPill.nextChange(lines, after: time)
            #expect(next > time)
            #expect(same(TerminalPill.frame(lines, at: time), TerminalPill.frame(lines, at: next - 0.0001)))
            time = next + 0.00001
        }
    }

    @Test func breathingStaysInRangeAndLoops() {
        for t in stride(from: 0.0, to: 6, by: 0.05) {
            for curve in [Breathing<EmptyView>.Curve.reversing, .restarting] {
                let v = Breathing<EmptyView>.value(at: t, duration: 1.4, curve: curve)
                #expect(v >= 0 && v <= 1)
            }
        }
        #expect(Breathing<EmptyView>.value(at: 1.4, duration: 1.4, curve: .reversing) > 0.999)
        #expect(Breathing<EmptyView>.value(at: 2.8, duration: 1.4, curve: .reversing) < 0.001)
    }
}
