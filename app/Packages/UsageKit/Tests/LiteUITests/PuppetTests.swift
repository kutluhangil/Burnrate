import AppKit
import SwiftUI
import Testing
@testable import LiteUI

/// The fighters' poses.
@MainActor
struct PuppetTests {
    @Test func everyActHasPicturesInsideItsSheet() {
        for tool in LiteTools.providers {
            let puppet = Puppet(tool)
            for act in Act.allCases {
                let frame = puppet.frame(act, 0), lit = frame.sprite.cells.count { $0 != 46 }
                #expect(frame.sprite.width == ToolCharacter.width + 2 * Puppet.margin && lit > 60, "\(tool) \(act)")
                #expect(puppet.frame(act, -1).sprite.cells.count == frame.sprite.cells.count)
            }
            // A punch reaches further than a guard, so a blow can be seen.
            #expect(reach(puppet.frame(.jab, 0)) > reach(puppet.frame(.idle, 0)) + 3)
        }
    }

    /// The rightmost lit column.
    private func reach(_ frame: Puppet.Frame) -> Int {
        frame.sprite.cells.indices.filter { frame.sprite.cells[$0] != 46 }.map { $0 % frame.sprite.width }.max() ?? 0
    }

    /// Every pose of every character: `BURNRATE_ARENA_SHEET=/tmp/arena` (a folder).
    @Test func rendersPoses() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_ARENA_SHEET"] else { return }
        let acts = Act.allCases.flatMap { act in (0..<(act == .run ? 6 : act == .tumble ? 4 : 2)).map { (act, $0) } }
        let sheet = VStack(alignment: .leading, spacing: 4) {
            ForEach(LiteTools.providers, id: \.self) { tool in
                let puppet = Puppet(tool)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach([0, 1], id: \.self) { line in
                        HStack(spacing: 2) {
                            ForEach(Array(acts.enumerated()).filter { $0.offset / 24 == line }, id: \.offset) { _, act in
                                let sprite = puppet.frame(act.0, act.1).sprite
                                let rows = (0..<sprite.height).map { y in
                                    String(bytes: sprite.cells[y * sprite.width..<(y + 1) * sprite.width], encoding: .utf8) ?? ""
                                }
                                PixelArtView(art: PixelArt(rows: rows), inks: ToolCharacter.of(tool).inks, pixel: 2)
                            }
                        }
                    }
                }
            }
        }
        let renderer = ImageRenderer(content: sheet.padding(6).background(Color(white: 0.13)))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            .write(to: URL(fileURLWithPath: "\(dir)/poses.png"))
    }
}
