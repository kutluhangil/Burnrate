import AppKit
import SwiftUI
import Testing
@testable import LiteUI

@MainActor
struct WindowSizeTests {
    /// The settings are taller than a 13-inch MacBook's screen; their last button must stay in reach.
    @Test(arguments: [600, 860, 2000] as [CGFloat]) func windowsFitTheScreen(height: CGFloat) throws {
        let name = "window-size-\(height)", defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let prefs = LitePreferences(defaults: defaults), folders = FolderAccess(defaults: defaults), store = LiteStore()
        store.rehearse(SampleData.events())
        let settings = natural(LiteSettings(prefs: prefs, folders: folders) {})
        #expect(fitted(LiteSettings(prefs: prefs, folders: folders) {}, height) == CGSize(width: 460, height: min(settings.height, height)))
        let honours = natural(HonoursView(store: store, prefs: prefs))
        #expect(fitted(HonoursView(store: store, prefs: prefs), height) == CGSize(width: 480, height: min(honours.height, height)))
        #expect(natural(LiteTour(prefs: prefs, folders: folders) {}).height < 600)
        #expect(natural(WeekView(store: store, prefs: prefs) { _, _ in }).height < 600)
    }

    private func natural(_ view: some View) -> CGSize { NSHostingController(rootView: view).view.fittingSize }
    private func fitted(_ view: some View, _ height: CGFloat) -> CGSize { natural(FittedPage(maxHeight: height, page: view)) }
}
