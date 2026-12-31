import MacVitals
import SwiftUI

/// The Mac's load, Keep Awake and Settings.
struct LiteFooter: View {
    let prefs: LitePreferences
    let keepAwake: KeepAwake
    let actions: LiteActions
    let still: Bool

    var body: some View {
        HStack(spacing: 14) {
            if prefs.showMac { VitalsMeters(still: still) }
            Spacer(minLength: 0)
            CupButton(keepAwake: keepAwake, still: still)
            Menu {
                Button(L("Levels and badges…"), action: actions.openHonours)
                Button(L("Week's card…"), action: actions.openWeek)
                Divider()
                CurrencyPicker(prefs: prefs).pickerStyle(.menu)
                Button(L("Settings…"), action: actions.openSettings)
                Button(L("How it works…"), action: actions.openTour)
                Divider()
                Button(L("Quit Tokenjutsu"), action: actions.quit)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.second)
                    .frame(width: 28, height: 24).contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(L("Menu"))
        }
        .padding(.horizontal, Slab.inset)
        .frame(height: 26)
    }
}

/// CPU and memory, read every two seconds while the panel is open.
private struct VitalsMeters: View {
    let still: Bool
    @State private var cpu: Double?
    @State private var memory: Double?
    @Environment(\.locale) private var locale
    private static let dots = 7

    var body: some View {
        HStack(spacing: 14) {
            meter(L("CPU"), still ? 24 : cpu)
            meter(L("Mem"), still ? 61 : memory)
        }
        .task {
            guard !still else { return }
            let reader = CPUReader()
            memory = MemoryReader.sample()?.usedPercent
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                cpu = reader.sample()?.usage
                memory = MemoryReader.sample()?.usedPercent
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func meter(_ name: String, _ value: Double?) -> some View {
        HStack(spacing: 6) {
            Text(name).engraved().fixedSize()
            DotBar(lit: Int(((value ?? 0) / 100 * Double(Self.dots)).rounded()), color: Ink.cloud, count: Self.dots)
            Text(value.map { ($0 / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale)) } ?? "–").readout()
                .frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Keep Awake as a cup in dots: grey and empty while off, full and steaming while on.
private struct CupButton: View {
    let keepAwake: KeepAwake
    let still: Bool
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let on = keepAwake.isOn
        Button { keepAwake.toggle() } label: {
            Group {
                if on && !still && !reduceMotion {
                    TimelineView(.periodic(from: .now, by: 0.6)) { context in
                        CupPicture(isOn: true, tick: Int(context.date.timeIntervalSinceReferenceDate / 0.6))
                    }
                } else {
                    CupPicture(isOn: on, tick: 0)
                }
            }
            .frame(width: 32, height: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(hover ? 0.09 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(on ? L("The Mac stays awake. Click to let it sleep again.")
            : L("Stops the Mac from going to sleep while idle. The display can still sleep."))
        .accessibilityLabel(L("Keep Awake"))
        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// The cup itself; `tick` moves the steam.
struct CupPicture: View {
    let isOn: Bool
    let tick: Int

    var body: some View {
        Canvas { context, _ in
            for (y, row) in Self.rows(on: isOn, tick: tick).enumerated() {
                for (x, letter) in row.enumerated() where letter != "." {
                    let color: Color = switch letter {
                    case "F": Ink.sun
                    case "~": Ink.second
                    default: isOn ? Ink.text : Ink.second
                    }
                    context.fill(Path(CGRect(x: CGFloat(x) * 2, y: CGFloat(y) * 2, width: 2, height: 2)), with: .color(color))
                }
            }
        }
        .frame(width: 22, height: 20)
    }

    /// C the cup, F the coffee, ~ the steam in two steps.
    private static func rows(on: Bool, tick: Int) -> [String] {
        let steam = tick.isMultiple(of: 2) ? [".~...~.....", "..~...~....", ".~...~....."] : ["..~...~....", ".~...~.....", "..~...~...."]
        let fill = on ? "F" : "."
        let body = ["CCCCCCCCC..", "C#######CCC", "C#######C.C", "C#######CCC", ".C#####C...", "..CCCCC....", "CCCCCCCCC.."]
        return (on ? steam : Array(repeating: "...........", count: 3)) + body.map { $0.replacing("#", with: fill) }
    }
}
