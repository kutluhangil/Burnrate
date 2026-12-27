import AppKit
import SwiftUI
import UsageCore
import UsageTools

/// Manual update check card in General settings: queries GitHub Releases only on click.
struct UpdatesCard: View {
    let shown: Bool
    @State private var state = CheckState.idle

    private enum CheckState: Equatable {
        case idle, checking, upToDate, failed
        case available(UpdateCheck.Release)
    }

    private var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.5.0"
    }

    var body: some View {
        SettingsCard(icon: "arrow.down.circle.fill", title: L("Updates"),
                     footer: L("Checks GitHub Releases only when you click.")) {
            SettingsRow(label: L("Version \(currentVersion)"), detail: statusText, detailColor: statusColor, last: true) {
                control
            }
        }
        .reveal(3, shown: shown)
    }

    private var statusText: String? {
        switch state {
        case .idle: nil
        case .checking: L("Checking…")
        case .upToDate: L("You have the latest version.")
        case .available(let release): L("Version \(release.version) is available")
        case .failed: L("Could not check for updates.")
        }
    }

    private var statusColor: Color? {
        switch state {
        case .upToDate: Theme.live
        case .available: Theme.accent
        case .failed: Theme.over
        default: nil
        }
    }

    @ViewBuilder
    private var control: some View {
        switch state {
        case .checking:
            ProgressView().controlSize(.small)
        case .available(let release):
            HStack(spacing: 6) {
                Button(L("Download")) {
                    NSWorkspace.shared.open(UpdateCheck.download(release))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
                .controlSize(.small)
                Button(L("Check again")) { startCheck() }
                    .controlSize(.small)
            }
        case .idle:
            Button(L("Check for updates")) { startCheck() }
                .controlSize(.small)
        case .upToDate:
            Button(L("Check again")) { startCheck() }
                .controlSize(.small)
        case .failed:
            Button(L("Try again")) { startCheck() }
                .controlSize(.small)
        }
    }

    private func startCheck() {
        guard state != .checking else { return }
        state = .checking
        let version = currentVersion
        Task {
            let outcome = await UpdateCheck.check(currentVersion: version)
            withAnimation(Theme.openSpring) {
                switch outcome {
                case .upToDate: state = .upToDate
                case .available(let release): state = .available(release)
                case .failed: state = .failed
                }
            }
        }
    }
}
