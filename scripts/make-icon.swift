// Draws every UsageAI Bar icon procedurally (no master bitmap): Bit, the pixel robot,
// on a warm charcoal tile, with a chest light in the four provider colours.
// Writes the macOS AppIcon set, docs/design/icon.png and the Linux hicolor PNGs.
// Usage: swift scripts/make-icon.swift [repo-root]
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
func at(_ path: String) -> URL { root.appendingPathComponent(path) }

func color(_ hex: UInt32) -> NSColor {
    NSColor(red: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

// Same grid as the menu bar sprite. `#` body, `o` eyes, `1-4` antenna tip and chest light.
let bit = [
    "......1.....",
    "......#.....",
    "...######...",
    "..########..",
    "..##o##o##..",
    "..########..",
    "...######...",
    "..#.1234.#..",
    "..#......#..",
    "...######...",
    "...#....#...",
    "..##....##..",
]
let ink = color(0xF5EDE3)
let palette: [Character: NSColor] = [
    "#": ink, "o": color(0x1C1714),
    "1": color(0xD97757), "2": color(0x7A8CFF), "3": color(0x5FBF7A), "4": color(0x6BA8FF),
]

enum Tile { case squircle, rounded }

func render(_ px: Int, tile: Tile) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS grid: 824/1024 body with a soft shadow; Linux: a near-full rounded square.
    let inset = tile == .squircle ? s * 100 / 1024 : s * 0.04
    let body = CGRect(x: 0, y: 0, width: s, height: s).insetBy(dx: inset, dy: inset)
    let shape = NSBezierPath(roundedRect: body, xRadius: body.width * (tile == .squircle ? 0.225 : 0.2),
                             yRadius: body.width * (tile == .squircle ? 0.225 : 0.2))
    if tile == .squircle {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.03, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        NSColor.black.setFill()
        shape.fill()
        ctx.restoreGState()
    }
    ctx.saveGState()
    shape.addClip()
    NSGradient(colors: [color(0x4A372C), color(0x221B17), color(0x121010)], atLocations: [0, 0.55, 1],
               colorSpace: .deviceRGB)!.draw(in: body, angle: -90)
    // A faint warm glow behind the robot.
    NSGradient(colors: [color(0xD97757).withAlphaComponent(0.28), color(0xD97757).withAlphaComponent(0)])!
        .draw(fromCenter: CGPoint(x: body.midX, y: body.midY + body.height * 0.05), radius: 0,
              toCenter: CGPoint(x: body.midX, y: body.midY + body.height * 0.05), radius: body.width * 0.48, options: [])
    // Ground line.
    ink.withAlphaComponent(0.12).setFill()
    NSBezierPath(roundedRect: CGRect(x: body.midX - body.width * 0.28, y: body.minY + body.height * 0.17,
                                     width: body.width * 0.56, height: max(1, body.height * 0.012)),
                 xRadius: 2, yRadius: 2).fill()
    ctx.restoreGState()

    // Robot, pixel-snapped so small sizes stay crisp.
    let cell = max(1, (body.width * 0.62 / 12).rounded(.down))
    let w = cell * 12
    let origin = CGPoint(x: (body.midX - w / 2).rounded(), y: (body.minY + body.height * 0.18).rounded())
    for (r, row) in bit.enumerated() {
        for (c, ch) in row.enumerated() where ch != "." {
            palette[ch]?.setFill()
            CGRect(x: origin.x + CGFloat(c) * cell, y: origin.y + CGFloat(bit.count - 1 - r) * cell,
                   width: cell, height: cell).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func write(_ data: Data, _ path: String) throws {
    try FileManager.default.createDirectory(at: at(path).deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: at(path))
}

let set = "app/App/Resources/Assets.xcassets/AppIcon.appiconset"
var images: [[String: String]] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try write(render(pt * scale, tile: .squircle), "\(set)/\(name)")
        images.append(["idiom": "mac", "size": "\(pt)x\(pt)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["version": 1, "author": "xcode"]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: at("\(set)/Contents.json"))
try #"{"info":{"author":"xcode","version":1}}"#.write(to: at("app/App/Resources/Assets.xcassets/Contents.json"), atomically: true, encoding: .utf8)
try write(render(1024, tile: .squircle), "docs/design/icon.png")

for px in [48, 64, 128, 256, 512] {
    try write(render(px, tile: .rounded), "linux/data/icons/\(px).png")
}
print("icons written")
