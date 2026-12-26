import MacMonitor
import SwiftUI

/// The Keep Awake switch, drawn as a coffee cup: an empty cup on the sand while off; on black glass
/// while on, filled with coffee and steaming. A round button beside the panel's title, and with
/// its name in a capsule in the dashboard.
struct KeepAwakeButton: View {
    let keepAwake: KeepAwake
    var showsTitle = false
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let on = keepAwake.isOn
        Button {
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.barSpring) { keepAwake.toggle() }
        } label: {
            HStack(spacing: 5) {
                CoffeeCup(on: on, still: reduceMotion)
                if showsTitle { Text(L("Keep Awake")).font(.system(size: 11.5)) }
            }
            .foregroundStyle(on ? Dot.ink : Dot.sandInk)
            .padding(.leading, showsTitle ? 9 : 5)
            .padding(.trailing, showsTitle ? 12 : 5)
            .frame(height: 28)
            .background {
                Capsule().fill(Color.white.opacity(hover ? 0.7 : 0.45))
                Capsule().fill(Dot.glass).opacity(on ? 1 : 0)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(CupPress(still: reduceMotion))
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
        .help(on ? L("The Mac stays awake. Click to let it sleep again.")
            : L("Stops the Mac from going to sleep while idle. The display can still sleep."))
        .accessibilityLabel(L("Keep Awake"))
        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// The cup gives a little under the pointer.
private struct CupPress: ButtonStyle {
    let still: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !still ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// A line-drawn cup on its saucer, 18 points square. On: coffee rises in it and steam sways above.
private struct CoffeeCup: View {
    let on: Bool
    let still: Bool

    var body: some View {
        ZStack {
            CupBody()
                .fill(Dot.orange)
                .mask(alignment: .bottom) {
                    // The cup's inside spans y 7–14.5 of 18; full leaves a rim of air at the top.
                    Rectangle().frame(height: on ? 9.2 : 3)
                }
            CupBody().stroke(style: Self.line)
            CupHandleAndSaucer().stroke(style: Self.line)
            Breathing(active: on && !still, duration: 1.3, curve: .reversing, fps: 12) { sway in
                Steam(sway: sway * 2 - 1).stroke(style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            }
            .opacity(on ? 0.85 : 0)
            .offset(y: on ? 0 : 3)
        }
        .frame(width: 18, height: 18)
        // Without steam the cup sits in the middle; it settles down to make room for it.
        .offset(y: on ? 0 : -2.5)
        .accessibilityHidden(true)
    }

    private static let line = StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
}

/// A straight rim, sides that round into a narrower foot.
private struct CupBody: Shape {
    func path(in _: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 2.8, y: 7))
            p.addLine(to: CGPoint(x: 12.8, y: 7))
            p.addLine(to: CGPoint(x: 12.8, y: 10))
            p.addCurve(to: CGPoint(x: 8.6, y: 14.5), control1: CGPoint(x: 12.8, y: 12.8), control2: CGPoint(x: 11.2, y: 14.5))
            p.addLine(to: CGPoint(x: 7, y: 14.5))
            p.addCurve(to: CGPoint(x: 2.8, y: 10), control1: CGPoint(x: 4.4, y: 14.5), control2: CGPoint(x: 2.8, y: 12.8))
            p.closeSubpath()
        }
    }
}

private struct CupHandleAndSaucer: Shape {
    func path(in _: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 12.8, y: 8))
            p.addCurve(to: CGPoint(x: 12.2, y: 12), control1: CGPoint(x: 16.9, y: 7.4), control2: CGPoint(x: 16.4, y: 12))
            p.move(to: CGPoint(x: 3.6, y: 16.8))
            p.addLine(to: CGPoint(x: 12, y: 16.8))
        }
    }
}

/// Two wisps that lean one way and then the other; `sway` runs −1…1.
private struct Steam: Shape {
    let sway: Double

    func path(in _: CGRect) -> Path {
        Path { p in
            for (x, lean) in [(5.9, sway), (9.7, -sway)] {
                let d = lean * 1.5
                p.move(to: CGPoint(x: x, y: 4.9))
                p.addCurve(to: CGPoint(x: x, y: 0.9), control1: CGPoint(x: x + d, y: 3.6), control2: CGPoint(x: x - d, y: 2.2))
            }
        }
    }
}
