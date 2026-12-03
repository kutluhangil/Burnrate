import SwiftUI
import UsageUI

/// Menu bar shell. Phase 4 replaces the static label with the animated sprite and wires the core.
@main
struct UsageAIBarApp: App {
    var body: some Scene {
        MenuBarExtra {
            PanelView()
        } label: {
            Image(systemName: "chart.bar.fill")
        }
        .menuBarExtraStyle(.window)
    }
}
