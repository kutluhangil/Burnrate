import AppKit
import SwiftUI

/// A tool's own mark (Claude, Codex, Antigravity; see licenses/README.md), or its colour dot for a
/// tool without one.
struct ProviderLogo: View {
    let provider: String
    var size: CGFloat = 16

    var body: some View {
        if let image = Self.image(provider) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Circle().fill(Theme.providerColor(provider)).frame(width: size * 0.4, height: size * 0.4)
                .frame(width: size, height: size)
        }
    }

    private static let images: [String: NSImage] = Dictionary(uniqueKeysWithValues: ["claude", "codex", "antigravity"].compactMap { id in
        Bundle.module.url(forResource: "logo-\(id)", withExtension: "png").flatMap(NSImage.init(contentsOf:)).map { (id, $0) }
    })

    static func image(_ provider: String) -> NSImage? { images[provider] }
}
