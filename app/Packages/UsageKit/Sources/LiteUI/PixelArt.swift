import AppKit
import SwiftUI

/// A small picture in dots, one letter per ink; "." is an unlit dot.
struct PixelArt: Equatable, Sendable {
    let rows: [String]
    var width: Int { rows.map(\.count).max() ?? 0 }
    var height: Int { rows.count }

    /// Inks every picture shares. A character adds its own colour (A) and that colour's shade (B).
    static let inks: [Character: UInt32] = [
        "K": 0x17181A, "E": 0x17181A, "W": 0xF2EEE6, "V": 0xF2EEE6, "Y": 0xDCB364, "G": 0x8E9196,
        "D": 0x55585D, "C": 0x8FE3B4, "R": 0xE0705A,
        "P": 0x9AA8F5,
        "M": 0x86CEAB, "O": 0xE88A4A,
    ]

    /// Every lit dot with its ink.
    func eachDot(inks: [Character: UInt32] = PixelArt.inks, _ body: (_ x: Int, _ y: Int, _ rgb: UInt32) -> Void) {
        for (y, row) in rows.enumerated() {
            for (x, letter) in row.enumerated() {
                if let rgb = inks[letter] { body(x, y, rgb) }
            }
        }
    }

    /// The app's mark: gold and grey dots, as on its icon.
    static let mark = PixelArt(rows: ["Y.Y....", ".YYY...", "YYYGG..", ".YGGGG.", "GGGGGGG", ".GGGGG.", "......."])
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(srgbRed: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// A `PixelArt` at a size; `lit` false draws it as a shadow of itself.
struct PixelArtView: View {
    let art: PixelArt
    var inks = PixelArt.inks
    let pixel: CGFloat
    var gap: CGFloat = 0
    var lit = true

    var body: some View {
        Canvas { context, _ in
            var paths: [UInt32: Path] = [:]
            art.eachDot(inks: inks) { x, y, rgb in
                let dot = CGRect(x: CGFloat(x) * pixel, y: CGFloat(y) * pixel, width: pixel - gap, height: pixel - gap)
                paths[rgb, default: Path()].addRect(dot)
            }
            for (rgb, path) in paths { context.fill(path, with: .color(lit ? Color(rgb: rgb) : Ink.off)) }
        }
        .frame(width: CGFloat(art.width) * pixel - gap, height: CGFloat(art.height) * pixel - gap)
        .accessibilityHidden(true)
    }
}
