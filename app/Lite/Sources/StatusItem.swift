import AppKit
import LiteUI
import MacVitals
import Observation
import SwiftUI
import UsageCore

/// The menu bar item: this hour's weather, today's number if wanted, and the panel under it.
@MainActor
final class StatusItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: LiteStore
    private let prefs: LitePreferences
    private let actions: LiteActions
    private let panel: DropPanel
    private var outsideClicks: Any?
    private var clock: Timer?

    init(store: LiteStore, prefs: LitePreferences, folders: FolderAccess, keepAwake: KeepAwake, actions: LiteActions) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        panel = DropPanel {
            NSHostingController(rootView: LitePanel(store: store, prefs: prefs, folders: folders, keepAwake: keepAwake, actions: actions))
        }
        super.init()
        item.autosaveName = "BurnrateLiteStatusItem"
        if let button = item.button {
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        panel.onClose = { [weak self] in self?.panelClosed() }
        observe()
        // The glyph follows the hour even while nothing is being used.
        let timer = Timer(timeInterval: 300, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.render() } }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func observe() {
        withObservationTracking { render() } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func render() {
        guard let button = item.button else { return }
        button.image = MenuGlyph.image(snapshot: store.snapshot, at: .now)
        let today = store.snapshot?.periods["today"].map {
            prefs.measure == .cost ? Format.money($0.cost, in: prefs.display(fx: store.snapshot?.fx)) : Format.tokens($0.tokens.total)
        }
        button.title = prefs.menuNumber ? today.map { " \($0)" } ?? "" : ""
        button.setAccessibilityLabel(["Burnrate Lite", today].compactMap(\.self).joined(separator: ", "))
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if panel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    func openPanel() {
        guard !panel.isVisible, let button = item.button, let window = button.window else { return }
        panel.show(below: window.convertToScreen(button.convert(button.bounds, to: nil)))
        button.highlight(true)
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
    }

    func closePanel() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        panelClosed()
    }

    private func panelClosed() {
        item.button?.highlight(false)
        if let monitor = outsideClicks { NSEvent.removeMonitor(monitor) }
        outsideClicks = nil
    }

    private func showMenu() {
        closePanel()
        guard let button = item.button else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit Burnrate Lite"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func openSettings() { actions.openSettings() }
}

/// A borderless panel under the menu bar item. Its content exists only while it is open, so a closed
/// panel draws nothing.
@MainActor
final class DropPanel: NSPanel {
    var onClose: (() -> Void)?
    private let makeContent: () -> NSViewController
    private var anchor = NSRect.zero
    private var sizing: NSKeyValueObservation?

    init(makeContent: @escaping () -> NSViewController) {
        self.makeContent = makeContent
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }

    func show(below anchor: NSRect) {
        self.anchor = anchor
        let content = makeContent()
        contentViewController = content
        place(content.view.fittingSize)
        sizing = content.observe(\.preferredContentSize, options: [.new]) { [weak self] _, change in
            MainActor.assumeIsolated {
                guard let size = change.newValue, size.height > 0 else { return }
                self?.place(size)
            }
        }
        (content as? any PreferredSizing)?.reportPreferredSize()
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        invalidateShadow()
    }

    /// Centred under the item and kept on its screen, the top edge just below the menu bar.
    private func place(_ size: NSSize) {
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
        setFrame(NSRect(x: x, y: anchor.minY - 6 - size.height, width: size.width, height: size.height), display: true)
        invalidateShadow()
    }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        sizing = nil
        contentViewController = nil
    }

    override func cancelOperation(_: Any?) {
        orderOut(nil)
        onClose?()
    }
}

/// Lets the panel ask a hosting controller of any root view to publish its size.
@MainActor
private protocol PreferredSizing {
    func reportPreferredSize()
}

extension NSHostingController: PreferredSizing {
    fileprivate func reportPreferredSize() { sizingOptions = .preferredContentSize }
}
