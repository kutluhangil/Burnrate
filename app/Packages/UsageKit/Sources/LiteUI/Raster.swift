import CoreGraphics
import Foundation

/// The arena's dots, painted anew for each frame and handed over as one small picture: thousands of
/// dots cost the screen no more than one image.
struct Raster {
    static let columns = 123
    /// Rows from the lowest crack of the floor (-4) up to the sky.
    static let rows = 75
    static let floor = 4

    private(set) var dots: [UInt32]

    init(fill: UInt32 = 0x222224) { dots = Array(repeating: fill, count: Self.columns * Self.rows) }

    /// `x` runs right and `y` up from the floor.
    mutating func dot(_ x: Int, _ y: Int, _ rgb: UInt32, alpha: Double = 1) {
        let row = Self.rows - 1 - Self.floor - y
        guard x >= 0, x < Self.columns, row >= 0, row < Self.rows else { return }
        let at = row * Self.columns + x
        dots[at] = alpha >= 1 ? rgb : Self.mix(dots[at], rgb, alpha)
    }

    mutating func dot(_ x: Double, _ y: Double, _ rgb: UInt32, alpha: Double = 1) {
        dot(Int(x.rounded()), Int(y.rounded()), rgb, alpha: alpha)
    }

    mutating func wash(_ rgb: UInt32, _ alpha: Double) {
        guard alpha > 0 else { return }
        for i in dots.indices { dots[i] = Self.mix(dots[i], rgb, alpha) }
    }

    /// Part of the way to another picture.
    mutating func blend(_ other: Raster, _ share: Double) {
        guard share < 1 else { return dots = other.dots }
        for i in dots.indices where dots[i] != other.dots[i] { dots[i] = Self.mix(dots[i], other.dots[i], share) }
    }

    /// Towards a cold grey.
    mutating func drain(_ share: Double) {
        guard share > 0 else { return }
        for i in dots.indices {
            let c = dots[i], light = ((c >> 16 & 0xFF) * 3 + (c >> 8 & 0xFF) * 5 + (c & 0xFF) * 2) / 10
            dots[i] = Self.mix(c, light << 16 | light << 8 | min(light + 10, 255), share)
        }
    }

    /// A straight line, whole dots.
    mutating func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ rgb: UInt32, alpha: Double = 1) {
        let steps = max(Int(max(abs(x1 - x0), abs(y1 - y0)).rounded(.up)), 1)
        for i in 0...steps {
            let k = Double(i) / Double(steps)
            dot(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k, rgb, alpha: alpha)
        }
    }

    /// A disc; `ink` colours a dot by its distance from the centre (0…1), nil leaves it out.
    mutating func disc(_ x: Double, _ y: Double, _ r: Double, _ ink: (_ d: Double, _ dx: Int, _ dy: Int) -> UInt32?) {
        let reach = Int(r.rounded(.up))
        for dy in -reach...reach {
            for dx in -reach...reach {
                let d = hypot(Double(dx), Double(dy)) / r
                if d <= 1, let rgb = ink(d, dx, dy) { dot(x + Double(dx), y + Double(dy), rgb) }
            }
        }
    }

    mutating func stamp(_ sprite: Sprite, _ inks: Inks, x: Int, y: Int, isFlipped: Bool = false, alpha: Double = 1) {
        for dy in 0..<sprite.height {
            for dx in 0..<sprite.width {
                guard let rgb = inks[sprite.cells[dy * sprite.width + dx]] else { continue }
                dot(x + (isFlipped ? sprite.width - 1 - dx : dx), y + sprite.height - 1 - dy, rgb, alpha: alpha)
            }
        }
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ p: Double) -> UInt32 {
        let share = Int32(min(max(p, 0), 1) * 256)
        func channel(_ shift: UInt32) -> UInt32 {
            let from = Int32(a >> shift & 0xFF), to = Int32(b >> shift & 0xFF)
            return UInt32(from + (to - from) * share / 256) << shift
        }
        return channel(16) | channel(8) | channel(0)
    }

    func image() -> CGImage? {
        guard let provider = CGDataProvider(data: dots.withUnsafeBytes { Data($0) } as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        return CGImage(width: Self.columns, height: Self.rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Self.columns * 4,
                       space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// A `PixelArt` ready to be stamped many times a frame.
struct Sprite: Equatable {
    let cells: [UInt8]
    let width: Int
    let height: Int

    init(_ art: PixelArt) { self.init(rows: art.rows) }

    init(cells: [UInt8], width: Int) { (self.cells, self.width, height) = (cells, width, cells.count / width) }

    init(rows: [String]) {
        width = rows.map(\.count).max() ?? 0
        height = rows.count
        cells = rows.flatMap { Array($0.utf8) }
    }
}

/// Colours by letter.
struct Inks: Equatable {
    private var table = [UInt32?](repeating: nil, count: 128)

    init(_ inks: [Character: UInt32]) {
        for (letter, rgb) in inks { if let code = letter.asciiValue { table[Int(code)] = rgb } }
    }

    subscript(_ code: UInt8) -> UInt32? { table[Int(code)] }

    /// Every ink the same, for shadows, outlines and a blow's flash.
    func flat(_ rgb: UInt32) -> Inks {
        var copy = self
        copy.table = table.map { $0 == nil ? nil : rgb }
        return copy
    }

    /// The character's coat (A) and shade (B) in other colours.
    func dyed(_ color: UInt32, _ shade: UInt32) -> Inks {
        var copy = self
        copy.table[Int(UInt8(ascii: "A"))] = color
        copy.table[Int(UInt8(ascii: "B"))] = shade
        return copy
    }

    /// Every ink part of the way to `rgb`.
    func tinted(_ rgb: UInt32, _ share: Double) -> Inks {
        var copy = self
        copy.table = table.map { $0.map { Raster.mix($0, rgb, share) } }
        return copy
    }
}
