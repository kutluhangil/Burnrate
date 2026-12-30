import ServiceManagement
import SwiftUI
import UsageCore

/// The folders and the options, in one window. The first run shows the same window with a welcome
/// on top: opening a folder is the only thing the app needs.
public struct LiteSettings: View {
    @Bindable var prefs: LitePreferences
    let folders: FolderAccess
    let welcome: Bool
    let done: () -> Void

    public init(prefs: LitePreferences, folders: FolderAccess, welcome: Bool, done: @escaping () -> Void) {
        self.prefs = prefs
        self.folders = folders
        self.welcome = welcome
        self.done = done
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            section(L("Folders")) {
                ForEach(ToolFolder.all) { FolderRow(folder: $0, folders: folders) }
                note(L("Burnrate Lite reads token counts, model names, times and project folder names.") + " "
                    + L("It never keeps your prompts or the replies, and nothing leaves your Mac.") + " "
                    + L("The limits file also holds your Claude account details; the app takes only the percentages and reset times."))
            }
            Rule()
            section(L("Display")) {
                row(L("Show")) {
                    Picker(L("Show"), selection: $prefs.measure) {
                        Text(L("Cost")).tag(Measure.cost)
                        Text(L("Tokens")).tag(Measure.tokens)
                    }
                    .pickerStyle(.segmented)
                }
                row(L("Currency")) {
                    Picker(L("Currency"), selection: $prefs.currency) {
                        ForEach(CurrencyDisplay.codes, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                toggle(L("Today's number in the menu bar"), $prefs.menuNumber)
                toggle(L("Status words while a tool works"), $prefs.menuVerb)
                row(L("Screen")) {
                    Picker(L("Screen"), selection: $prefs.screen) {
                        ForEach(ScreenTint.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                row(L("Claude plan, to estimate its limits")) { PlanPicker(provider: "claude", prefs: prefs) }
                toggle(L("CPU and memory"), $prefs.showMac)
                toggle(L("Sample data"), $prefs.sampleData, detail: L("Made-up usage in place of your logs, to look around."))
            }
            Rule()
            section(L("General")) {
                LoginToggle()
                toggle(L("Update prices daily"), $prefs.updatePrices,
                       detail: L("Downloads a public price list, and exchange rates for euro or lira. Sends nothing about you."))
            }
            Rule()
            footer
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(Ink.sun)
        .padding(.horizontal, 24)
        .padding(.top, 34)
        .padding(.bottom, 20)
        .frame(width: 460)
        .background(LinearGradient(colors: [Color(white: 0.185), Color(white: 0.125)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            PixelArtView(art: .mark, pixel: 6, gap: 1.2)
            VStack(alignment: .leading, spacing: 3) {
                Text(welcome ? L("Welcome to Burnrate Lite") : L("Burnrate Lite Settings"))
                    .font(.system(size: 19, weight: .bold)).foregroundStyle(Ink.text)
                if welcome {
                    Text(L("See what your AI coding tools use, with a small character at work for each.") + " "
                        + L("Allow the folder of each tool you use."))
                        .font(.system(size: 12)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            note(L("Costs are estimates at public API prices, not a bill.") + " "
                + L("Claude Code, Codex, Antigravity, Gemini and Copilot are trademarks of their owners.") + " "
                + L("Burnrate Lite is independent of them."))
            HStack(spacing: 14) {
                Link(L("Privacy Policy"), destination: LiteLinks.privacy).foregroundStyle(Ink.rain)
                Link(L("Support"), destination: LiteLinks.support).foregroundStyle(Ink.rain)
                Text(verbatim: Self.version).foregroundStyle(Ink.engraved)
                Spacer()
                Button(welcome ? L("Start") : L("Done"), action: done).buttonStyle(SlabButton(prominent: true))
                    .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 11.5))
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).engraved().accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title).font(.system(size: 12.5)).foregroundStyle(Ink.text).accessibilityHidden(true)
            Spacer()
            control().labelsHidden().fixedSize()
        }
    }

    private func toggle(_ title: String, _ value: Binding<Bool>, detail: String? = nil) -> some View {
        OptionRow(title: title, detail: detail) { Toggle(title, isOn: value) }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
    }

    private static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
}

public enum LiteLinks {
    public static let privacy = URL(string: "https://burnrate.kutluhangil.dev/lite/privacy.html")!
    public static let support = URL(string: "https://burnrate.kutluhangil.dev/lite/support.html")!
}

private struct OptionRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: detail == nil ? .center : .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12.5)).foregroundStyle(Ink.text).accessibilityHidden(true)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Ink.second).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 16)
            control.labelsHidden()
        }
    }
}

/// One tool's folder: closed until the user allows it, and closed again with one click.
private struct FolderRow: View {
    let folder: ToolFolder
    let folders: FolderAccess

    var body: some View {
        let url = folders.open[folder.id]
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(folder.providers, id: \.self) { Rectangle().fill(LiteTools.color($0)).frame(width: 7, height: 7) }
            }
            .opacity(url == nil ? 0.4 : 1)
            .frame(width: 18, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(folder.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Ink.text)
                Text(state(url)).font(.system(size: 11)).foregroundStyle(folders.problems[folder.id] == nil ? Ink.second : Ink.sun)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if url == nil {
                Button(L("Allow…")) { folders.choose(folder) }.buttonStyle(SlabButton())
                    .accessibilityLabel(folder.isFile ? L("Allow the file with Claude Code's limits") : L("Allow the \(folder.name) folder"))
            } else {
                Button(L("Close")) { folders.forget(folder) }.buttonStyle(SlabButton())
                    .accessibilityLabel(folder.isFile ? L("Close the file with Claude Code's limits") : L("Close the \(folder.name) folder"))
            }
        }
    }

    private func state(_ url: URL?) -> String {
        switch (folders.problems[folder.id], folder.isFile) {
        case (.wrongFolder, false): L("That folder has no logs. Choose \(folder.path).")
        case (.wrongFolder, true): L("That is another file. Choose \(folder.path).")
        case (.unreadable, false): L("The folder could not be opened. Allow it again.")
        case (.unreadable, true): L("The file could not be opened. Allow it again.")
        case (nil, _): url == nil ? "~/\(folder.path)" : L("Open, read only")
        }
    }
}

/// Off until the user turns it on; the system keeps the setting.
private struct LoginToggle: View {
    @State private var enabled = SMAppService.mainApp.status == .enabled

    var body: some View {
        OptionRow(title: L("Open at login")) {
            Toggle(L("Open at login"), isOn: Binding(get: { enabled }, set: { on in
                if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                enabled = SMAppService.mainApp.status == .enabled
            }))
        }
    }
}
