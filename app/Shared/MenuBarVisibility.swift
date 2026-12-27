import AppKit

/// Tells whether the menu bar item can be seen at all: not while the displays sleep, the session
/// is switched away, or the menu bar is hidden by a full-screen app. Nothing should be drawn then.
/// `onChange` also runs, with the same value, when displays are added or removed.
@MainActor
final class MenuBarVisibility {
    private(set) var isVisible = true
    private let window: () -> NSWindow?
    private let onChange: (Bool) -> Void
    private var tokens: [NSObjectProtocol] = []

    init(window: @escaping () -> NSWindow?, onChange: @escaping (Bool) -> Void) {
        self.window = window
        self.onChange = onChange
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            tokens.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.set(false) }
            })
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            tokens.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.recheck() }
            })
        }
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self.map { $0.onChange($0.isVisible) } }
        })
        tokens.append(NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main
        ) { [weak self] note in
            let changed = (note.object as AnyObject?).map(ObjectIdentifier.init)
            MainActor.assumeIsolated {
                guard let self, let window = self.window(), changed == ObjectIdentifier(window) else { return }
                self.recheck()
            }
        })
    }

    private func recheck() {
        set(window()?.occlusionState.contains(.visible) ?? true)
    }

    private func set(_ visible: Bool) {
        guard visible != isVisible else { return }
        isVisible = visible
        onChange(visible)
    }
}
