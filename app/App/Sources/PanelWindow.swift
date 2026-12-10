import AppKit
import SwiftUI
import UsageUI

/// Borderless frosted panel that drops down from the status item. Its top edge stays pinned under
/// the item: when the page changes, the window grows or shrinks downward in one smooth move, and it
/// never gets taller than the screen below the menu bar (the page scrolls inside past that). The
/// SwiftUI view exists only while the panel is open, so a closed panel costs nothing.
@MainActor
final class PanelWindow: NSPanel {
    var onClose: (() -> Void)?
    private var anchor: NSRect = .zero
    private let makeRoot: () -> PanelView
    /// False while the opening plays; size changes then land at once, under the opening.
    private var settled = false

    init(makeRoot: @escaping () -> PanelView) {
        self.makeRoot = makeRoot
        super.init(contentRect: NSRect(x: 0, y: 0, width: Theme.panelWidth, height: 500),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .statusBar
        hasShadow = true
        isOpaque = false
        backgroundColor = .clear
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        animationBehavior = .none // PanelRoot animates the opening itself
    }

    override var canBecomeKey: Bool { true }

    func show(below anchor: NSRect) {
        self.anchor = anchor
        settled = false
        let host = NSHostingController(rootView: PanelRoot(panel: makeRoot(), maxHeight: maxHeight))
        host.sizingOptions = .preferredContentSize
        let container = PanelContainer(host: host) { [weak self] size in self?.fit(height: size.height) }
        contentViewController = container
        setFrame(target(height: host.view.fittingSize.height), display: false)
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        // The shadow follows the content's shape once the opening animation has settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.settled = true
            self?.invalidateShadow()
        }
    }

    /// The room under the status item on its screen, less a margin at the bottom.
    private var maxHeight: CGFloat {
        let visible = screen(for: anchor)?.visibleFrame ?? .zero
        return max(anchor.minY - 6 - visible.minY - 8, 240)
    }

    private func screen(for anchor: NSRect) -> NSScreen? {
        NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main
    }

    /// The frame for a height: centred under the item, kept on screen, top edge just below it.
    private func target(height: CGFloat) -> NSRect {
        let visible = screen(for: anchor)?.visibleFrame ?? .zero
        let h = min(height, maxHeight)
        var x = anchor.midX - Theme.panelWidth / 2
        x = min(max(x, visible.minX + 8), visible.maxX - Theme.panelWidth - 8)
        return NSRect(x: x, y: anchor.minY - 6 - h, width: Theme.panelWidth, height: h)
    }

    /// Follows the page's height: the top stays put and the bottom edge moves.
    private func fit(height: CGFloat) {
        guard anchor != .zero else { return }
        let frame = target(height: height)
        guard abs(frame.height - self.frame.height) > 0.5 || abs(frame.minY - self.frame.minY) > 0.5 else { return }
        guard settled, isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            setFrame(frame, display: true)
            invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.invalidateShadow() }
        }
    }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        contentViewController = nil
    }

    override func cancelOperation(_: Any?) {
        orderOut(nil)
        onClose?()
    }
}

/// Holds the SwiftUI page as a child, so a change in its preferred size reaches the panel to animate
/// instead of resizing the window from the bottom up.
@MainActor
private final class PanelContainer: NSViewController {
    private let host: NSViewController
    private let onSize: (NSSize) -> Void

    init(host: NSViewController, onSize: @escaping (NSSize) -> Void) {
        self.host = host
        self.onSize = onSize
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
        view = NSView()
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.width, .height]
        view.addSubview(host.view)
    }

    override func preferredContentSizeDidChange(for viewController: NSViewController) {
        onSize(viewController.preferredContentSize)
    }
}
