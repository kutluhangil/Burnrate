import AppKit
import ImageIO

/// State passed to the Lottie-backed menu bar sprite renderer.
public struct SpriteState: Sendable {
    public var phase: Double
    public var working: Bool
    public var provider: String
    /// Points the character is raised by, for the hop when a turn finishes.
    public var lift: CGFloat

    public init(phase: Double = 0, working: Bool = false, provider: String = "claude", lift: CGFloat = 0) {
        self.phase = phase
        self.working = working
        self.provider = provider
        self.lift = lift
    }
}

public struct SpriteClipInfo: Sendable, Equatable {
    public let id: String
    public let frames: Int
    public let fps: Double
    public let aspect: CGFloat
}

private struct SpriteManifest: Decodable {
    struct Clip: Decodable {
        let frames: Int
        let fps: Double
        let width: Int
        let height: Int
    }
    let idle: String
    let defaultWorking: String
    let working: [String: String]
    let clips: [String: Clip]
}

private struct LoadedClip: Sendable {
    let info: SpriteClipInfo
    let frameWidth: Int
    let frameHeight: Int
    let image: CGImage
}

private final class SpriteAtlas: @unchecked Sendable {
    static let shared = SpriteAtlas()

    private let manifest: SpriteManifest?
    private let clips: [String: LoadedClip]
    /// Aspect of the widest clip, so the slot (and the text after it) keeps its place between clips.
    let widestAspect: CGFloat

    private init() {
        guard let url = Bundle.module.url(forResource: "sprites-manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let parsed = try? JSONDecoder().decode(SpriteManifest.self, from: data)
        else {
            manifest = nil
            clips = [:]
            widestAspect = 1
            return
        }
        manifest = parsed
        var loaded: [String: LoadedClip] = [:]
        for (id, meta) in parsed.clips {
            guard let imgURL = Bundle.module.url(forResource: "sprite-\(id)", withExtension: "png"),
                  let source = CGImageSourceCreateWithURL(imgURL as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  meta.frames > 0, meta.width > 0, meta.height > 0
            else { continue }
            let info = SpriteClipInfo(
                id: id,
                frames: meta.frames,
                fps: max(meta.fps, 1),
                aspect: CGFloat(meta.width) / CGFloat(meta.height)
            )
            loaded[id] = LoadedClip(info: info, frameWidth: meta.width, frameHeight: meta.height, image: cgImage)
        }
        clips = loaded
        widestAspect = loaded.values.map(\.info.aspect).max() ?? 1
    }

    func clip(working: Bool, provider: String) -> LoadedClip? {
        guard let manifest else { return nil }
        let id = working ? (manifest.working[provider] ?? manifest.defaultWorking) : manifest.idle
        return clips[id] ?? clips[manifest.defaultWorking] ?? clips.values.first
    }
}

public enum MenuBarSprites {
    public static let size = NSSize(width: 22, height: 22)

    /// Width of the character's slot in the menu bar: the widest clip at the bar height.
    public static var slotWidth: CGFloat { ceil(size.height * SpriteAtlas.shared.widestAspect) }

    public static func clipInfo(working: Bool, provider: String) -> SpriteClipInfo {
        SpriteAtlas.shared.clip(working: working, provider: provider)?.info
            ?? SpriteClipInfo(id: "fallback", frames: 1, fps: 12, aspect: 1)
    }

    public static func frameIndex(phase: Double, working: Bool, provider: String) -> Int {
        let info = clipInfo(working: working, provider: provider)
        let wrapped = phase - floor(phase)
        return min(max(Int(wrapped * Double(info.frames)), 0), max(0, info.frames - 1))
    }

    public static func draw(_ kind: Mascot, _ s: SpriteState, in rect: NSRect) {
        guard kind != .none, let clip = SpriteAtlas.shared.clip(working: s.working, provider: s.provider) else { return }
        let wrapped = s.phase - floor(s.phase)
        let idx = min(max(Int(wrapped * Double(clip.info.frames)), 0), max(0, clip.info.frames - 1))
        let sliceRect = CGRect(x: idx * clip.frameWidth, y: 0, width: clip.frameWidth, height: clip.frameHeight)
        guard let slice = clip.image.cropping(to: sliceRect),
              let ctx = NSGraphicsContext.current?.cgContext else { return }

        let targetAspect = clip.info.aspect
        let rectAspect = rect.width / max(rect.height, 1)
        let drawRect: CGRect
        if rectAspect > targetAspect {
            let w = rect.height * targetAspect
            drawRect = CGRect(x: rect.midX - w / 2, y: rect.minY, width: w, height: rect.height)
        } else {
            let h = rect.width / targetAspect
            drawRect = CGRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h)
        }

        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(slice, in: drawRect.offsetBy(dx: 0, dy: s.lift))
        ctx.restoreGState()
    }
}

/// Builds the status item image: character plus optional text.
public enum MenuBarRenderer {
    public static func image(kind: Mascot, state: SpriteState, text: String?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
        let textSize = text.map { ($0 as NSString).size(withAttributes: attrs) } ?? .zero
        // With no character and no text, Claude still shows so the item never disappears.
        let drawn: Mascot = (kind == .none && text == nil) ? .claude : kind
        let spriteWidth: CGFloat = drawn == .none ? 0 : MenuBarSprites.slotWidth
        let gap: CGFloat = (text != nil && drawn != .none) ? 4 : 0
        let size = NSSize(width: spriteWidth + gap + ceil(textSize.width), height: MenuBarSprites.size.height)
        let image = NSImage(size: size, flipped: false) { rect in
            if drawn != .none {
                MenuBarSprites.draw(drawn, state, in: NSRect(x: 0, y: 0, width: spriteWidth, height: rect.height))
            }
            if let text {
                (text as NSString).draw(at: NSPoint(x: spriteWidth + gap, y: (rect.height - textSize.height) / 2),
                                        withAttributes: attrs)
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    public static func previewImage(kind: Mascot, state: SpriteState, height: CGFloat = 44) -> NSImage {
        let drawn: Mascot = kind == .none ? .claude : kind
        let info = MenuBarSprites.clipInfo(working: state.working, provider: state.provider)
        let width = max(ceil(height * info.aspect), height)
        let box = NSSize(width: width, height: height)
        let image = NSImage(size: box, flipped: false) { rect in
            MenuBarSprites.draw(drawn, state, in: rect)
            return true
        }
        image.isTemplate = false
        return image
    }
}
