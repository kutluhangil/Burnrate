import AppKit
import SwiftUI
import Testing
@testable import LiteUI

@MainActor
struct LiteTourTests {
    /// Return moves on from every step, and only the last one ends the tour.
    @Test func returnWalksToTheEnd() async throws {
        let name = "burnrate-lite-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var ends = 0
        let tour = LiteTour(prefs: LitePreferences(defaults: defaults), folders: FolderAccess(defaults: defaults),
                            step: .welcome, still: true) { ends += 1 }
        let window = NSWindow(contentViewController: NSHostingController(rootView: tour))
        window.layoutIfNeeded()
        for step in LiteTour.Step.allCases {
            #expect(ends == 0, "ended before \(step)")
            let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                    windowNumber: window.windowNumber, context: nil, characters: "\r",
                                                    charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            #expect(window.performKeyEquivalent(with: key), "\(step)")
            try await Task.sleep(for: .milliseconds(50))
            window.layoutIfNeeded()
        }
        #expect(ends == 1)
    }
}
