import AppKit
import MacMonitor
import Observation
import UsageCore
import UsageUI

/// Owns the menu bar item: the animated Lottie character, the optional text, the panel (left click)
/// and a small menu (right click).
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let store: UsageStore
    private let prefs: Preferences
    private let actions: PanelActions
    private let mac: MacMonitor
    private let docker: DockerMonitor
    private let panel: PanelWindow
    private var outsideClickMonitor: Any?
    private var timer: Timer?
    private var currentInterval: TimeInterval = 0
    private var phase = 0.0
    private var lastProvider = "claude"
    private var text: String?
    private var lastFrame = ""
    private var hopStartedAt: Date?
    private var hopTimer: Timer?
    private var textSecond = 0
    private var visibility: MenuBarVisibility?
    private static let hopDuration: TimeInterval = 0.36
    private static let hopHeight: CGFloat = 3

    init(store: UsageStore, prefs: Preferences, actions: PanelActions, mac: MacMonitor, docker: DockerMonitor,
         keepAwake: KeepAwake) {
        self.store = store
        self.prefs = prefs
        self.actions = actions
        self.mac = mac
        self.docker = docker
        panel = PanelWindow { PanelView(store: store, prefs: prefs, actions: actions, mac: mac, docker: docker, keepAwake: keepAwake) }
        super.init()

        item.autosaveName = "BurnrateStatusItem"
        if let button = item.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Burnrate")
        }
        panel.onClose = { [weak self] in self?.panelDidClose() }
        watchVisibility()
        observe()
    }

    private var onScreen: Bool { visibility?.isVisible ?? true }

    /// Nothing is drawn while the item cannot be seen, so the animation timer stops then. A change of
    /// displays is reported too: how many draw the item sets the frame stride.
    private func watchVisibility() {
        visibility = MenuBarVisibility(
            window: { [weak self] in self?.item.button?.window },
            onChange: { [weak self] visible in
                guard let self else { return }
                if visible {
                    text = menuText
                    render()
                }
                updateTimer()
            }
        )
    }

    // MARK: Rendering

    private func observe() {
        withObservationTracking {
            mac.want(.menuBar, prefs.menuTemperature)
            mac.want(.panel, panel.isVisible && prefs.showMac)
            docker.want(.panel, panel.isVisible && prefs.showDocker)
            text = menuText
            item.button?.toolTip = panel.isVisible ? nil : tooltip
            render()
            updateTimer()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    private var currency: CurrencyDisplay { prefs.display(fx: store.snapshot?.fx) }

    private var baseMenuText: String? {
        switch prefs.menuText {
        case .none: nil
        case .todayCost: store.period("today").map { Format.money($0.cost, in: currency) }
        case .weekCost: store.period("week").map { Format.money($0.cost, in: currency) }
        case .todayTokens: store.period("today").map { Format.tokens($0.tokens.total) }
        case .tightestLimit: tightestLimit.map { "\(Int($0.usedPercent.rounded()))%" }
        }
    }

    private var tightestLimit: LimitCard? {
        LimitBoard.tightest(store.limitCards(network: prefs.showQuotas))
    }

    private var activeSession: LiveSession? {
        store.working.max { $0.lastEventAt < $1.lastEventAt }
    }

    /// "48°" before the text: the CPU sensors' average, when the setting is on and the Mac reports one.
    private var temperatureText: String? {
        guard prefs.menuTemperature, let celsius = mac.snapshot?.thermal.cpu?.average else { return nil }
        return MacText.degrees(celsius)
    }

    private var menuText: String? {
        let base = [temperatureText, baseMenuText].compactMap { $0 }.joined(separator: " · ")
        return WorkingStatus.menuLabel(
            base: base.isEmpty ? nil : base,
            startedAt: activeSession?.startedAt,
            now: Date(),
            options: WorkingStatus.Options(
                showText: prefs.showWorkingText,
                showTimer: prefs.showWorkingTimer,
                language: prefs.language
            )
        )
    }

    /// Redraws only when the sprite clip/frame or text differs from what is shown.
    private func render() {
        guard let button = item.button else { return }
        if let lead = store.leadProvider { lastProvider = lead }
        let kind = prefs.character
        let working = store.isWorking
        let clip = MenuBarSprites.clipInfo(working: working, provider: lastProvider)
        let frameIndex = MenuBarSprites.frameIndex(phase: phase, working: working, provider: lastProvider)
        let lift = hopLift
        let frame = "\(kind.rawValue) \(clip.id) \(frameIndex) \(lift) \(text ?? "")"
        guard frame != lastFrame else { return }
        lastFrame = frame
        let state = SpriteState(phase: phase, working: working, provider: lastProvider, lift: lift)
        button.image = MenuBarRenderer.image(kind: kind, state: state, text: text)
    }

    private var tooltip: String {
        var parts = ["Burnrate"]
        if let today = store.period("today") {
            parts.append(String(localized: "Today ~\(Format.money(today.cost, in: currency))"))
        }
        if let card = tightestLimit {
            parts.append("\(Theme.providerName(card.provider)) \(LimitText.windowName(card)) \(Int(card.usedPercent.rounded()))%")
        }
        if let s = store.working.first {
            parts.append("\(Theme.providerName(s.provider)) · \(s.project)")
        }
        return parts.joined(separator: " · ")
    }

    private var spriteAnimates: Bool {
        prefs.character != .none && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private var textAnimates: Bool {
        store.isWorking && (prefs.showWorkingText || prefs.showWorkingTimer)
    }

    private var timerInterval: TimeInterval? {
        guard onScreen else { return nil }
        if spriteAnimates {
            let clip = MenuBarSprites.clipInfo(working: store.isWorking, provider: lastProvider)
            return MenuBarSprites.stride(working: store.isWorking, smooth: prefs.smoothCharacter,
                                         displays: NSScreen.screens.count, fps: clip.fps) / clip.fps
        }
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
        guard timer == nil || abs(currentInterval - interval) > 0.001 else { return }
        timer?.invalidate()
        currentInterval = interval
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance(by: interval) }
        }
        t.tolerance = interval * 0.4
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func advance(by dt: TimeInterval) {
        if spriteAnimates {
            let clip = MenuBarSprites.clipInfo(working: store.isWorking, provider: lastProvider)
            let duration = Double(clip.frames) / clip.fps
            phase = (phase + dt / duration).truncatingRemainder(dividingBy: 1)
        }
        // Only the working timer changes the text between store updates, and it shows seconds.
        let second = Int(Date().timeIntervalSinceReferenceDate)
        if textAnimates, second != textSecond {
            textSecond = second
            text = menuText
        }
        render()
    }

    /// A short jump when a turn finishes; skipped with no character or with Reduce Motion.
    func hop() {
        guard spriteAnimates, onScreen else { return }
        hopStartedAt = Date()
        hopTimer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.stepHop() }
        }
        RunLoop.main.add(t, forMode: .common)
        hopTimer = t
    }

    private func stepHop() {
        render()
        guard hopLift == 0 else { return }
        hopTimer?.invalidate()
        hopTimer = nil
        hopStartedAt = nil
    }

    /// Height of the hop now, rounded to half points so Retina frames stay crisp.
    private var hopLift: CGFloat {
        guard let start = hopStartedAt else { return 0 }
        let t = Date().timeIntervalSince(start) / Self.hopDuration
        guard t < 1 else { return 0 }
        return (Self.hopHeight * sin(.pi * t) * 2).rounded() / 2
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
        mac.want(.panel, prefs.showMac)
        docker.want(.panel, prefs.showDocker)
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
        mac.want(.panel, false)
        docker.want(.panel, false)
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
        menu.addItem(withTitle: String(localized: "Quit Burnrate"), action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuOpenPanel() { openPanel() }

    @objc private func menuSettings() { actions.openSettings() }
}
