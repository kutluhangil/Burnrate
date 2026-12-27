import AppKit
import DotKit
import Foundation
import SwiftUI
import Testing
@testable import UsageUI

@MainActor
struct DotTilesTests {
    @Test func everyGlyphIsSevenRowsOfOneWidth() {
        for (ch, rows) in DotFont.glyphs {
            #expect(rows.count == DotFont.rows, "\(ch)")
            #expect(Set(rows.map(\.count)).count == 1, "\(ch)")
            #expect(rows.allSatisfy { $0.allSatisfy { $0 == "0" || $0 == "1" } }, "\(ch)")
        }
    }

    @Test func coversWhatThePanelPrints() {
        for ch in "0123456789$€£₺%-—~.,:°hmsdkKMBG " {
            #expect(DotFont.glyphs[ch] != nil, "missing \(ch)")
        }
    }

    @Test func unknownCharactersDrawAsSpace() {
        #expect(DotFont.glyph("Ж") == DotFont.glyph(" "))
    }

    @Test func measuresText() {
        // "$1": two 5-column glyphs, dot 5, dot gap 2, glyph gap 6.
        let size = DotFont.size(of: "$1", dot: 5)
        let glyph: CGFloat = 33 // 5 dots of 5 + 4 gaps of 2
        #expect(size.width == glyph + 6 + glyph)
        #expect(size.height == 47) // 7 dots of 5 + 6 gaps of 2
        #expect(DotFont.size(of: "", dot: 5).width == 0)
    }

    /// Renders every DotTiles part on the sand ground to a PNG when BURNRATE_SNAPSHOT_DIR is set.
    @Test func rendersGallery() async throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_SNAPSHOT_DIR"] else { return }
        _ = NSApplication.shared
        let host = NSHostingView(rootView: Gallery())
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: host.frame.size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        let end = Date().addingTimeInterval(2.5)
        while Date() < end {
            try await Task.sleep(for: .milliseconds(16))
            Self.spinRunLoop()
        }
        let scale: CGFloat = 2
        let size = host.bounds.size
        let ctx = try #require(CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                         bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.scaleBy(x: scale, y: scale)
        try #require(window.contentView?.superview?.layer ?? host.layer).render(in: ctx)
        let image = try #require(ctx.makeImage())
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: URL(fileURLWithPath: dir), withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("dottiles-gallery.png"))
        window.orderOut(nil)
    }
}

extension DotTilesTests {
    static func spinRunLoop() { RunLoop.main.run(until: Date().addingTimeInterval(0.016)) }
}

/// Every part once: the hero number with its slider, the four other footers, a label row and badge.
private struct Gallery: View {
    static let hours = [0, 0, 0, 1, 2, 3, 3, 2, 1, 2, 3, 3, 2, 3, 2, 1, 0, 0, 1, 2, 0, 0, 0, 0]

    var body: some View {
        VStack(alignment: .leading, spacing: Dot.gap) {
            Text(verbatim: "Burnrate").font(Dot.title).foregroundStyle(Dot.sandInk)
            VStack(alignment: .leading, spacing: 12) {
                DotLabel(text: "Cost · all tools", trailing: "↑ 18%")
                DotNumber(value: 12.4, format: { String(format: "$%.2f", $0) }, dot: 6)
                DrawIn { TickSlider(fraction: 0.62, progress: $0) }
            }
            .padding(Dot.padding).dotTile()
            HStack(spacing: Dot.gap) {
                tile("Tokens", "4.2M") { DrawIn { DotActivity(levels: Self.hours, progress: $0) } }
                tile("Active time", "3h12m") { DrawIn { BlockStrip(values: [6, 2, 9, 3, 4, 1, 7], progress: $0) } }
            }
            HStack(spacing: Dot.gap) {
                tile("Spend", "$148") { DrawIn { StepBars(values: [6, 9, 4, 12, 8, 3, 2, 10, 14, 6, 18, 11, 16, 12], progress: $0) } }
                tile("Month", "$312") { DrawIn { RiseBars(done: 9, total: 31, progress: $0) } }
            }
            HStack {
                Text(verbatim: "Limits").font(Dot.label).foregroundStyle(Dot.sandInk2)
                Spacer()
                DotBadge(text: "measured · on device")
            }
            HStack(spacing: Dot.gap) {
                tile("Claude · 5 h", "64%", dot: Theme.providerColor("claude")) { DrawIn { TickSlider(fraction: 0.64, progress: $0) } }
                tile("Budget", "112%") { DrawIn { TickSlider(fraction: 1.12, progress: $0) } }
            }
        }
        .padding(Dot.padding)
        .frame(width: Theme.panelWidth)
        .sandPanel()
        .padding(24)
        .background(Color(white: 0.12))
    }

    private func tile(_ label: String, _ text: String, dot: Color? = nil, @ViewBuilder footer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            DotLabel(text: label, dot: dot)
            DotMatrixText(text: text, dot: 3)
            footer()
        }
        .padding(Dot.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dotTile()
    }
}
