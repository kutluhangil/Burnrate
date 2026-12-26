import MacMonitor
import SwiftUI
import UsageCore

/// What the dashboard asks the app to do.
public struct DashboardActions {
    public var export: (String) -> Void
    public var openSettings: () -> Void

    public init(export: @escaping (String) -> Void = { _ in }, openSettings: @escaping () -> Void = {}) {
        self.export = export
        self.openSettings = openSettings
    }
}

/// The big window: the panel is the summary, this is the detail. Overview, AI, Mac and Docker tabs on
/// the same sand and black glass, with Keep Awake in the header.
public struct DashboardView: View {
    public enum Tab: String, CaseIterable, Sendable { case overview, ai, mac, docker }

    let store: UsageStore
    let prefs: Preferences
    let mac: MacMonitor?
    let docker: DockerMonitor?
    let keepAwake: KeepAwake?
    let actions: DashboardActions
    @Binding var tab: Tab

    public init(store: UsageStore, prefs: Preferences, mac: MacMonitor?, docker: DockerMonitor?,
                keepAwake: KeepAwake?, actions: DashboardActions, tab: Binding<Tab>) {
        self.store = store
        self.prefs = prefs
        self.mac = mac
        self.docker = docker
        self.keepAwake = keepAwake
        self.actions = actions
        _tab = tab
    }

    public static let minSize = CGSize(width: 900, height: 640)

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            ScrollView {
                content
                    .padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollIndicators(.automatic)
        }
        .padding(.horizontal, 22)
        .padding(.top, 34)
        .frame(minWidth: Self.minSize.width, minHeight: Self.minSize.height, alignment: .topLeading)
        .foregroundStyle(Dot.sandInk)
        .background(SandBackground())
        .environment(\.currency, prefs.display(fx: store.snapshot?.fx))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Burnrate").font(.system(size: 22, weight: .semibold))
                Text(verbatim: Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 12)).foregroundStyle(Dot.sandInk2)
            }
            Spacer(minLength: 12)
            SandPicker(selection: $tab, options: Tab.allCases.map { ($0, Self.name($0)) })
                .frame(width: 380)
            Spacer(minLength: 12)
            if let keepAwake { KeepAwakeButton(keepAwake: keepAwake, showsTitle: true) }
            FooterButton(icon: "gearshape", label: L("Settings"), action: actions.openSettings)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .overview: OverviewTab(store: store, prefs: prefs, mac: mac, docker: docker)
        case .ai: AITab(store: store, prefs: prefs, export: actions.export)
        case .mac: MacTab(mac: mac)
        case .docker: DockerTab(report: docker?.report)
        }
    }

    static func name(_ tab: Tab) -> String {
        switch tab {
        case .overview: L("Overview")
        case .ai: L("AI")
        case .mac: L("Mac")
        case .docker: L("Docker")
        }
    }
}

// MARK: Shared pieces

/// A label and a value on one line inside a tile.
struct DetailRow: View {
    let label: String
    let value: String
    var dot: Color?
    var valueColor: Color = Dot.ink

    var body: some View {
        HStack(spacing: 8) {
            if let dot { Circle().fill(dot).frame(width: 6, height: 6) }
            Text(verbatim: label).foregroundStyle(Dot.ink2).lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: value).foregroundStyle(valueColor).lineLimit(1)
        }
        .font(Dot.rowValue)
    }
}

/// A thin bar for a 0–100 share.
struct ShareBar: View {
    let percent: Double
    var color: Color = Dot.ink

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(color).frame(width: geo.size.width * min(max(percent, 0), 100) / 100)
            }
        }
        .frame(height: 4)
    }
}

/// A sand-coloured section title above tiles.
struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(verbatim: text).font(.system(size: 13, weight: .medium)).foregroundStyle(Dot.sandInk2).padding(.top, 6)
    }
}
