import AppKit

/// The system's About window with the version and the licences of the open source software inside.
@MainActor
public enum AboutPanel {
    public static func show() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: licences, attributes: [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.labelColor,
        ])])
    }

    private static var licences: String {
        Bundle.main.url(forResource: "core", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}
