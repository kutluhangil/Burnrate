// Renders every UsageAI Bar icon from docs/design/icon-master.png (Token Totem).
// Writes the macOS AppIcon set, docs/design/icon.png and the Linux/Windows 48–512 PNGs.
// Usage: swift scripts/make-icon.swift [repo-root]
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
func at(_ path: String) -> URL { root.appendingPathComponent(path) }

let masterURL = at("docs/design/icon-master.png")
guard let masterImage = NSImage(contentsOf: masterURL),
      let masterCG = masterImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("error: could not load \(masterURL.path)\n", stderr)
    exit(1)
}

enum Tile { case squircle, rounded }

func render(_ px: Int, tile: Tile) -> Data {
    let s = CGFloat(px)
    guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fatalError("failed to create CGContext")
    }
    ctx.interpolationQuality = .high

    // macOS grid: 824/1024 squircle with a soft drop shadow; Linux & Windows: near-full rounded square.
    let inset = tile == .squircle ? s * 100.0 / 1024.0 : s * 0.04
    let yShift = tile == .squircle ? s * 10.0 / 1024.0 : 0
    let body = CGRect(x: inset, y: inset + yShift, width: s - inset * 2, height: s - inset * 2)
    let radius = tile == .squircle ? s * 185.0 / 1024.0 : body.width * 0.2
    let shape = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    if tile == .squircle {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 12.0 / 1024.0),
                      blur: s * 30.0 / 1024.0,
                      color: CGColor(gray: 0, alpha: 0.36))
        ctx.addPath(shape)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
    }

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    ctx.draw(masterCG, in: body)
    ctx.restoreGState()

    guard let out = ctx.makeImage(),
          let data = NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:]) else {
        fatalError("failed to encode PNG")
    }
    return data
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
print("icons written from docs/design/icon-master.png")
