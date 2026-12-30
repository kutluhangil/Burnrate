import AppKit
import SwiftUI
import Testing
@testable import LiteUI

/// Every ultra from its charge to its end, a string of hits and what the mouse does, a row each:
/// `BURNRATE_ARENA_SHEET=/tmp/arena` (a folder).
@MainActor
struct SkillRenders {
    private static let place = ArenaPicture(place: ArenaPlace(ground: .volcano, light: .moon))

    @Test func rendersSkills() throws {
        guard let dir = ProcessInfo.processInfo.environment["BURNRATE_ARENA_SHEET"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try Self.write(Skill.allCases.map(ultra) + [ultra(nil)], to: "\(dir)/skills.png")
        try Self.write([rush(), rage(), clicks(), revenge()], to: "\(dir)/moves.png")
    }

    private func fight(seed: UInt64) -> Fight {
        let fight = Fight(seed: seed)
        fight.update(corners: [Corner(tool: "claude", isAwake: true, agents: 2), Corner(tool: "codex", isAwake: true),
                               Corner(tool: "antigravity", isAwake: true)], leader: 0, lava: 0)
        return fight
    }

    private func run(_ fight: Fight, _ seconds: Double) -> CGImage? {
        for _ in 0..<Int(seconds * 25) { fight.step(40) }
        return Self.place.frame(of: fight).image()
    }

    /// Without a skill, two beams that meet.
    private func ultra(_ skill: Skill?) -> [CGImage?] {
        for seed in 1...200 {
            let fight = fight(seed: UInt64(seed)), team = seed % 3
            if skill == nil { fight.energy = [0.5, 0.5, 0.5] }
            fight.blow(team: team, tokens: 9_000_000)
            for _ in 0..<50 where fight.ultra == nil { fight.step(40) }
            guard let u = fight.ultra, skill == nil ? u.isClash : u.skill == skill && !u.isClash else { continue }
            var shots: [CGImage?] = []
            for at in [500, 1150, 1400, Fight.impact(u) - 60, Fight.impact(u) + 90, Fight.impact(u) + 400] {
                while let now = fight.ultra, fight.time - now.start < at { fight.step(20) }
                shots.append(Self.place.frame(of: fight).image())
            }
            return shots
        }
        return []
    }

    private func rush() -> [CGImage?] {
        let fight = fight(seed: 8)
        fight.blow(team: 1, tokens: 200_000)
        for _ in 0..<80 where fight.head(1)?.move?.nextHit == nil { fight.step(20) }
        return (0..<6).map { _ in run(fight, 0.12) }
    }

    private func rage() -> [CGImage?] {
        let fight = fight(seed: 8)
        fight.update(corners: [Corner(tool: "claude", isAwake: true, isRaging: true), Corner(tool: "codex", isAwake: true),
                               Corner(tool: "antigravity", isAwake: true)], leader: 0, lava: 0)
        fight.head(1)?.furyUntil = 5000
        return (0..<6).map { _ in run(fight, 0.24) }
    }

    private func clicks() -> [CGImage?] {
        let fight = fight(seed: 5)
        _ = run(fight, 0.2)
        guard let b = fight.head(1) else { return [] }
        fight.poke(b.center.x - 3, b.center.y - 2)
        let hit = [run(fight, 0.04), run(fight, 0.2)]
        fight.poke(20, 60)
        let bolt = [run(fight, 0.04)]
        _ = run(fight, 0.5)
        fight.poke(95, 50)
        let stars = [run(fight, 0.3)]
        _ = fight.grab(b.center.x, b.center.y)
        fight.carry(to: 60, 45)
        return hit + bolt + stars + [run(fight, 0.1)] + { fight.release(-300, 60); return [run(fight, 0.12)] }()
    }

    private func revenge() -> [CGImage?] {
        let fight = fight(seed: 6)
        _ = run(fight, 0.2)
        guard let b = fight.head(1) else { return [] }
        for _ in 0..<Fight.patience {
            fight.poke(b.center.x - 2, b.center.y - 1)
            _ = run(fight, 0.12)
        }
        return [0.1, 0.36, 0.2, 0.12, 0.5, 1].map { run(fight, $0) }
    }

    private static func write(_ rows: [[CGImage?]], to path: String) throws {
        let sheet = VStack(spacing: 5) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 5) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, image in
                        if let image { Image(decorative: image, scale: 1).interpolation(.none).resizable().frame(width: 246, height: 150) }
                    }
                }
            }
        }
        let renderer = ImageRenderer(content: sheet.padding(5).background(.black))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
    }
}
