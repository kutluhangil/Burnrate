import AppKit
import UsageCore

/// The menu bar picture: the character of the tool at work, or the last one asleep, and the text
/// beside it. One picture instead of an image and a title: AppKit draws the item again for every
/// display on every change, and laying out a title each time was most of its CPU.
public struct MenuPicture: Equatable {
    /// Steps a second while a tool works; asleep nothing moves.
    public static let stepsPerSecond = 2.5
    private static let pixel = 1.5
    private static let hop = 2
    private static let gap = 5.0

    private let provider: String
    private let art: PixelArt
    private let isHopping: Bool
    private let text: String?
    private let coat: Coat
    /// Moves the prism's colours.
    private let tick: Int

    public init(provider: String, working: Bool, step: Int, hopping: Bool = false, text: String? = nil,
                coat: Coat = .own) {
        let character = ToolCharacter.of(provider)
        self.provider = provider
        art = working || hopping ? character.working(step) : character.asleep
        isHopping = hopping
        self.text = text
        self.coat = coat
        tick = coat == .prism && working ? step * 3 : 0
    }

    @MainActor
    public func image() -> NSImage {
        let words = text.map {
            NSAttributedString(string: $0, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium),
                                                        .foregroundColor: NSColor.labelColor])
        }
        let wordsSize = words?.size() ?? .zero
        let sprite = NSSize(width: Double(ToolCharacter.width) * Self.pixel, height: Double(ToolCharacter.height + Self.hop) * Self.pixel)
        let width = sprite.width + (words == nil ? 0 : Self.gap + wordsSize.width.rounded(.up))
        let top = isHopping ? 0 : Self.hop, inks = ToolCharacter.of(provider).inks(coat, tick)
        return NSImage(size: NSSize(width: width, height: sprite.height), flipped: true) { [art] _ in
            art.eachDot(inks: inks) { x, y, rgb in
                NSColor(rgb: rgb).setFill()
                NSRect(x: Double(x) * Self.pixel, y: Double(y + top) * Self.pixel, width: Self.pixel, height: Self.pixel).fill()
            }
            words?.draw(at: NSPoint(x: sprite.width + Self.gap, y: (sprite.height - wordsSize.height) / 2))
            return true
        }
    }
}
