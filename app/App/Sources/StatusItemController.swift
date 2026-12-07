import AppKit
import Observation
import UsageCore
import UsageUI

/// Owns the menu bar item: the character, the optional text, the panel (left click)
/// and a small menu (right click). The animation timer exists only while an AI is
/// working or the finished-turn hop plays, so an idle app uses no CPU here.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: UsageStore
    private let prefs: Preferences
    private let actions: PanelActions
    private let panel: PanelWindow
    private var outsideClickMonitor: Any?
    private var timer: Timer?
    private var currentInterval: TimeInterval = 0
    private var phase = 0.0
    private var hopStarted: Date?
    private var lastProvider = "claude"
    private var text: String?
    private var lastFrame = ""

    private static let hopLength: TimeInterval = 0.6

    init(store: UsageStore, prefs: Preferences, actions: PanelActions) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        panel = PanelWindow { PanelView(store: store, prefs: prefs, actions: actions) }
        super.init()

        item.autosaveName = "UsageAIBarStatusItem"
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("UsageAI Bar")
        }
        panel.onClose = { [weak self] in self?.panelDidClose() }
        observe()
    }

    // MARK: Rendering

    private func observe() {
        withObservationTracking {
            text = menuText
            item.button?.toolTip = panel.isVisible ? nil : tooltip
            render()
            updateTimer()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private var hopProgress: Double {
        guard let start = hopStarted else { return 0 }
        let t = Date().timeIntervalSince(start) / Self.hopLength
        return t < 1 ? t : 0
    }

    private var currency: CurrencyDisplay { prefs.display(fx: store.snapshot?.fx) }

    private var baseMenuText: String? {
        switch prefs.menuText {
        case .none: nil
        case .todayCost: store.period("today").map { Format.money($0.cost, in: currency) }
        case .weekCost: store.period("week").map { Format.money($0.cost, in: currency) }
        case .todayTokens: store.period("today").map { Format.tokens($0.tokens.total) }
        }
    }

    private var activeSession: LiveSession? {
        store.working.max { $0.lastEventAt < $1.lastEventAt }
    }

    private var menuText: String? {
        WorkingStatus.menuLabel(
            base: baseMenuText,
            startedAt: activeSession?.startedAt,
            now: Date(),
            options: WorkingStatus.Options(
                showText: prefs.showWorkingText,
                showTimer: prefs.showWorkingTimer,
                language: prefs.language
            )
        )
    }

    /// Redraws only when the frame differs from the one shown. Every image change makes AppKit
    /// re-snapshot the menu bar item, so Bit and Unicode snap to discrete frames while continuous
    /// animations move smoothly.
    private func render() {
        guard let button = item.button else { return }
        if let lead = store.leadProvider { lastProvider = lead }
        let kind = prefs.character
        let resolved = kind.resolved(for: lastProvider)
        let pose: Double
        switch resolved {
        case .bit: pose = (phase * 4).rounded(.down) / 4
        case .unicode: pose = (phase * 10).rounded(.down) / 10
        default: pose = phase
        }
        let working = store.isWorking
        let frame = "\(kind.rawValue) \(resolved.rawValue) \(prefs.characterColor.rawValue) " +
            "\(lastProvider) \(pose) \(hopProgress) \(working) \(text ?? "")"
        guard frame != lastFrame else { return }
        lastFrame = frame
        let accent = prefs.characterColor == .provider ? Theme.providerNSColor(lastProvider) : NSColor.labelColor
        let state = SpriteState(phase: pose, hop: hopProgress, working: working, accent: accent, provider: lastProvider)
        button.image = MenuBarRenderer.image(kind: kind, state: state, text: text)
    }

    private var tooltip: String {
        var parts = ["UsageAI Bar"]
        if let today = store.period("today") {
            parts.append(String(localized: "Today ~\(Format.money(today.cost, in: currency))"))
        }
        if let s = store.working.first {
            parts.append("\(Theme.providerName(s.provider)) · \(s.project)")
        }
        return parts.joined(separator: " · ")
    }

    private var spriteAnimates: Bool {
        prefs.character != .none && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && (store.isWorking || hopStarted != nil)
    }

    private var textAnimates: Bool {
        store.isWorking && (prefs.showWorkingText || prefs.showWorkingTimer)
    }

    private var timerInterval: TimeInterval? {
        if spriteAnimates { return 1.0 / 18.0 }
        if textAnimates { return 1.0 }
        return nil
    }

    private func updateTimer() {
        guard let interval = timerInterval else {
            timer?.invalidate()
            timer = nil
            currentInterval = 0
            return
        }
        guard timer == nil || currentInterval != interval else { return }
        timer?.invalidate()
        currentInterval = interval
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance(by: interval) }
        }
        t.tolerance = interval / 3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Cycle length adapts to the active character, quicker with several sessions working at once.
    private func advance(by dt: TimeInterval) {
        if spriteAnimates {
            let resolved = prefs.character.resolved(for: lastProvider)
            let baseLoop = MenuBarSprites.loopDuration(for: resolved)
            let loop = baseLoop / sqrt(Double(min(max(store.working.count, 1), 3)))
            phase = (phase + dt / loop).truncatingRemainder(dividingBy: 1)
        }
        if let start = hopStarted, Date().timeIntervalSince(start) >= Self.hopLength {
            hopStarted = nil
            updateTimer()
        }
        text = menuText
        render()
    }

    func hop() {
        guard prefs.character != .none, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        hopStarted = Date()
        updateTimer()
    }

    // MARK: Clicks

    @objc private func clicked() {
        let right = NSApp.currentEvent?.type == .rightMouseUp
            || NSApp.currentEvent?.modifierFlags.contains(.control) == true
        if right { showMenu() } else { togglePanel() }
    }

    func togglePanel() {
        if panel.isVisible { closePanel() } else { openPanel() }
    }

    func openPanel() {
        guard !panel.isVisible, let button = item.button, let window = button.window else { return }
        if let m = outsideClickMonitor {
            NSEvent.removeMonitor(m)
            outsideClickMonitor = nil
        }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        panel.show(below: anchor)
        button.highlight(true)
        button.toolTip = nil // it would cover the panel's period picker
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }
    }

    func closePanel() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        panelDidClose()
    }

    private func panelDidClose() {
        item.button?.highlight(false)
        item.button?.toolTip = tooltip
        if let m = outsideClickMonitor {
            NSEvent.removeMonitor(m)
            outsideClickMonitor = nil
        }
    }

    private func showMenu() {
        closePanel()
        guard let button = item.button else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: String(localized: "Open Panel"), action: #selector(menuOpenPanel), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(menuSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: String(localized: "Quit UsageAI Bar"), action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuOpenPanel() { openPanel() }

    @objc private func menuSettings() { actions.openSettings() }
}
