// Draws Burnrate Lite's icon: the app's own dot-matrix sky, a sun over the skyline of a day's use.
// Writes app/Lite/Resources/Assets.xcassets. Usage: swift scripts/make-lite-icon.swift [repo-root]
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let set = root.appendingPathComponent("app/Lite/Resources/Assets.xcassets/AppIcon.appiconset")

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> CGColor { CGColor(srgbRed: white, green: white, blue: white, alpha: alpha) }
let sun = CGColor(srgbRed: 0.90, green: 0.72, blue: 0.38, alpha: 1)
let rain = CGColor(srgbRed: 0.604, green: 0.659, blue: 0.961, alpha: 1)
let mint = CGColor(srgbRed: 0.525, green: 0.808, blue: 0.671, alpha: 1)

let grid = 15
let ground = 12 // rows from the top; the horizon
let bars = [1, 2, 1, 3, 4, 2, 1, 1, 2, 4, 6, 5, 3, 4, 2]

/// The dot at a column and a row from the top.
func ink(_ x: Int, _ y: Int) -> CGColor {
    if y == ground { return gray(0.55) }
    if y > ground { return gray(0.17) }
    if ground - y <= bars[x] { return [sun, rain, mint][x / 2 % 3] }
    let dx = x - 5, dy = y - 5
    if dx * dx + dy * dy <= 6 { return sun }
    if (dx == 0 && abs(dy) == 4) || (dy == 0 && abs(dx) == 4) || (abs(dx) == 3 && abs(dy) == 3) { return sun }
    return gray(0.17)
}

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let body = CGRect(x: s * 100 / 1024, y: s * 110 / 1024, width: s * 824 / 1024, height: s * 824 / 1024)
    let shape = CGPath(roundedRect: body, cornerWidth: s * 185 / 1024, cornerHeight: s * 185 / 1024, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 12 / 1024), blur: s * 30 / 1024, color: gray(0, 0.36))
    ctx.addPath(shape)
    ctx.setFillColor(gray(0.1))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(shape)
    ctx.clip()
    let ramp = CGGradient(colorsSpace: nil, colors: [gray(0.2), gray(0.09)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(ramp, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
    let margin = body.width * 0.105
    let step = (body.width - margin * 2) / CGFloat(grid)
    for y in 0..<grid {
        for x in 0..<grid {
            ctx.setFillColor(ink(x, y))
            ctx.fill(CGRect(x: body.minX + margin + (CGFloat(x) + 0.1) * step, y: body.maxY - margin - (CGFloat(y) + 0.9) * step,
                            width: step * 0.8, height: step * 0.8))
        }
    }
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let file = "icon_\(points)@\(scale)x.png"
        try render(points * scale).write(to: set.appendingPathComponent(file))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": file])
    }
}
let info = ["author": "xcode", "version": 1] as [String: Any]
let options: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: options).write(to: set.appendingPathComponent("Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": info], options: options)
    .write(to: set.deletingLastPathComponent().appendingPathComponent("Contents.json"))
