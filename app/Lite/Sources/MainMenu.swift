import AppKit
import LiteUI

/// An app without a Dock icon shows no menu bar, but its menu still answers the usual keys while one
/// of its windows is in front.
@MainActor
enum MainMenu {
    static func make(target: AnyObject, settings: Selector, about: Selector) -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: String(localized: "About Burnrate Lite"), action: about, keyEquivalent: "").target = target
        app.addItem(withTitle: String(localized: "Settings…"), action: settings, keyEquivalent: ",").target = target
        app.addItem(withTitle: String(localized: "Hide Burnrate Lite"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: String(localized: "Quit Burnrate Lite"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = NSMenu(title: String(localized: "Window"))
        window.addItem(withTitle: String(localized: "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let bar = NSMenu()
        for menu in [app, edit, window] { bar.addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu }
        return bar
    }
}
