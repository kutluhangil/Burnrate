import AppKit
import LiteUI
import MacVitals
import Observation
import SwiftUI
import UsageCore

/// The menu bar item: the character of the tool at work, today's number, what it is up to, and the
/// panel under it. Its timer runs only while a tool works or the character hops.
@MainActor
final class StatusItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: LiteStore
    private let prefs: LitePreferences
    private let actions: LiteActions
    private let panel: DropPanel
    private var outsideClicks: Any?
    private var timer: Timer?
    private var step = 0
    private var shown: MenuPicture?
    private var hopsLeft = 0
    private var lastHop: Date?
    private var visibility: MenuBarVisibility?

    init(store: LiteStore, prefs: LitePreferences, folders: FolderAccess, keepAwake: KeepAwake, actions: LiteActions) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        panel = DropPanel { maxHeight in
            NSHostingController(rootView: LitePanel(store: store, prefs: prefs, folders: folders, keepAwake: keepAwake, actions: actions,
                                                    maxHeight: maxHeight))
        }
        super.init()
        item.autosaveName = "BurnrateLiteStatusItem"
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        panel.onClose = { [weak self] in self?.panelClosed() }
        visibility = MenuBarVisibility(window: { [weak self] in self?.item.button?.window }, onChange: { [weak self] _ in self?.render() })
        observe()
    }

    private func observe() {
        withObservationTracking {
            if store.hoppedAt != lastHop {
                lastHop = store.hoppedAt
                hopsLeft = 2
            }
            render()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private func render() {
        guard let button = item.button else { return }
        let isWorking = !store.working.isEmpty
        let today = store.snapshot?.periods["today"].map {
            prefs.measure == .cost ? Format.money($0.cost, in: prefs.display(fx: store.snapshot?.fx)) : Format.tokens($0.tokens.total)
        }
        let words = WorkingStatus.menuLabel(base: prefs.menuNumber ? today : nil, startedAt: store.lead?.startedAt,
                                            options: .init(showText: prefs.menuVerb, showTimer: false, language: .system))
        let picture = MenuPicture(provider: store.star, working: isWorking, step: step, hopping: hopsLeft > 0, text: words,
                                  coat: prefs.coat(store.star))
        if picture != shown {
            shown = picture
            button.image = picture.image()
        }
        let label = ["Burnrate Lite", today].compactMap(\.self).joined(separator: ", ")
        if button.accessibilityLabel() != label { button.setAccessibilityLabel(label) }
        updateTimer(isWorking: isWorking)
    }

    /// Reduce Motion keeps the character still; the words still change, so the timer only slows down.
    private func updateTimer(isWorking: Bool) {
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if still { hopsLeft = 0 }
        let runs = visibility?.isVisible != false && (hopsLeft > 0 || isWorking && (!still || prefs.menuVerb))
        guard runs else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let next = Timer(timeInterval: still ? 2 : 1 / MenuPicture.stepsPerSecond, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance(still: still) }
        }
        next.tolerance = next.timeInterval * 0.3
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func advance(still: Bool) {
        if !still { step = (step + 1) % 10_000 }
        hopsLeft = max(hopsLeft - 1, 0)
        render()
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
        menu.addItem(withTitle: String(localized: "Levels and badges…"), action: #selector(openHonours), keyEquivalent: "").target = self
        menu.addItem(withTitle: String(localized: "Week's card…"), action: #selector(openWeek), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: String(localized: "How it works…"), action: #selector(openTour), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit Burnrate Lite"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func openSettings() { actions.openSettings() }
    @objc private func openHonours() { actions.openHonours() }
    @objc private func openWeek() { actions.openWeek() }
    @objc private func openTour() { actions.openTour() }
}

/// A borderless panel under the menu bar item. Its content exists only while it is open, so a closed
/// panel draws nothing.
@MainActor
final class DropPanel: NSPanel {
    var onClose: (() -> Void)?
    private let makeContent: (_ maxHeight: CGFloat) -> NSViewController
    private static let gap: CGFloat = 6
    private var anchor = NSRect.zero
    private var home: NSScreen? { NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main }
    private var sizing: NSKeyValueObservation?

    init(makeContent: @escaping (_ maxHeight: CGFloat) -> NSViewController) {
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
        let content = makeContent(anchor.minY - Self.gap - (home?.visibleFrame.minY ?? 0) - 8)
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
        let visible = home?.visibleFrame ?? .zero
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
        setFrame(NSRect(x: x, y: anchor.minY - Self.gap - size.height, width: size.width, height: size.height), display: true)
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
