import Foundation

/// Where the day's fight is: another place each day, the sun over it by day and the moon by night.
struct ArenaPlace: Equatable {
    enum Ground: Int, CaseIterable { case volcano, ice, space }
    enum Light: Equatable { case sun, moon, redMoon }

    let ground: Ground
    let light: Light

    init(ground: Ground, light: Light) {
        self.ground = ground
        self.light = light
    }

    init(at now: Date, calendar: Calendar = .current) {
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        ground = Ground.allCases[day % Ground.allCases.count]
        light = switch calendar.component(.hour, from: now) {
        case 23: .redMoon
        case 7..<19: .sun
        default: .moon
        }
    }

    /// The sun or the moon.
    static let light = Lamp(x: 95, y: 50, radius: 10)
    struct Lamp { let x, y, radius: Double }

    /// Rows of lava over the floor: none until 23:00, then up to six at midnight.
    static func lava(at now: Date, calendar: Calendar = .current) -> Double {
        let time = calendar.dateComponents([.hour, .minute], from: now)
        return time.hour == 23 ? 1.5 + Double(time.minute ?? 0) / 60 * 4.5 : 0
    }

    /// The rim of a rock or the floor, its body and what glows in the cracks.
    struct Stone { let rim, body, deep, glow, ember: UInt32 }

    var stone: Stone {
        switch ground {
        case .volcano: Stone(rim: 0x9A8E88, body: 0x62595A, deep: 0x4A4446, glow: 0xE0705A, ember: 0x9A4A38)
        case .ice: Stone(rim: 0xC4D8E4, body: 0x6A8294, deep: 0x4A5C6A, glow: 0x6FB4DC, ember: 0x3F6E8C)
        case .space: Stone(rim: 0x9C93B4, body: 0x5E5872, deep: 0x45405A, glow: 0xB48CF0, ember: 0x644C8C)
        }
    }

    // MARK: The picture behind the fight

    func backdrop() -> Raster {
        var r = Raster()
        sky(&r)
        switch ground {
        case .volcano:
            volcano(&r)
            ridge(&r, 0x38302F, Ridge(base: 3, height: 13, pace: 12, offset: 15))
        case .ice:
            ridge(&r, 0x2C3640, Ridge(base: 10, height: 24, pace: 19, offset: 6), snow: 0x74889A)
            ridge(&r, 0x37434E, Ridge(base: 3, height: 14, pace: 12, offset: 15), snow: 0x8CA2B2)
        case .space:
            planet(&r)
            ridge(&r, 0x322E3F, Ridge(base: 2, height: 6, pace: 16, offset: 4))
        }
        rocks(&r)
        return r
    }

    private func sky(_ r: inout Raster) {
        let high: UInt32 = switch (light, ground) {
        case (.sun, .space): 0x1C1C26
        case (.sun, _): 0x2A3640
        case (.moon, _): 0x1E1E22
        case (.redMoon, _): 0x2C1C1C
        }
        for y in -Raster.floor..<Raster.rows {
            for x in 0..<Raster.columns { r.dot(x, y, Raster.mix(0x222224, high, Double(max(y - 8, 0)) / 45)) }
        }
        if ground == .space || light != .sun {
            for i in 0..<(ground == .space ? 70 : 26) {
                r.dot((i * 47 + 13) % Raster.columns, 24 + (i * 31 + i * i) % 46, i.isMultiple(of: 4) ? 0x9A98A4 : 0x55545C)
            }
        }
        switch light {
        case .sun:
            r.disc(Self.light.x, Self.light.y, 13) { d, _, _ in d > 0.78 ? 0x4A4232 : nil }
            r.disc(Self.light.x, Self.light.y, 9) { d, _, _ in d > 0.7 ? 0xB08A4A : 0xD0A75A }
        case .moon: moon(&r, 0x4C4A52, 0x3A3940)
        case .redMoon: moon(&r, 0xA8443A, 0x7C2E2A)
        }
    }

    private func moon(_ r: inout Raster, _ rgb: UInt32, _ crater: UInt32) {
        r.disc(Self.light.x, Self.light.y, Self.light.radius) { _, dx, dy in
            (dx + 3) * (dx + 3) + (dy - 2) * (dy - 2) < 7 || (dx - 4) * (dx - 4) + (dy + 4) * (dy + 4) < 4 ? crater : rgb
        }
    }

    /// A far mountain with fire in its mouth.
    private func volcano(_ r: inout Raster) {
        ridge(&r, 0x2C2829, Ridge(base: 6, height: 14, pace: 21, offset: 2))
        for y in 0..<38 {
            let half = 5 + Int(Double(38 - y) * 0.85)
            for x in (34 - half)...(34 + half) { r.dot(x, y, (x * 3 + y) % 11 == 0 ? 0x3A3132 : 0x322C2D) }
        }
        for x in 29...39 { r.dot(x, 37, 0xE0705A); r.dot(x, 36, 0x9A4A38) }
        for y in 14..<36 { r.dot(34 + (y / 4) % 3 - (36 - y) / 6, y, y.isMultiple(of: 3) ? 0xE0705A : 0x9A4A38) }
    }

    /// A planet with a ring, low on the left.
    private func planet(_ r: inout Raster) {
        r.disc(24, 48, 8) { _, dx, dy in (dy + 20 + dx / 4) % 5 < 2 ? 0x5A4E78 : 0x6C5F8E }
        for i in 0..<64 {
            let a = Double(i) / 64 * 2 * .pi, y = sin(a) * 3.4
            if y < 0 || abs(cos(a)) > 0.6 { r.dot(24 + cos(a) * 15, 48 + y + cos(a) * 3, 0x8A7FAE) }
        }
    }

    /// A saw of hills: its lowest row, the hills' height, half their width and where they start.
    private struct Ridge { let base, height, pace, offset: Double }

    private func ridge(_ r: inout Raster, _ rgb: UInt32, _ shape: Ridge, snow: UInt32? = nil) {
        for x in 0..<Raster.columns {
            let wave = abs(((Double(x) + shape.offset) / shape.pace).truncatingRemainder(dividingBy: 2) - 1)
            let top = Int(shape.base + shape.height * wave + Double(x * 13 % 5) * 0.5)
            for y in 0..<top { r.dot(x, y, snow != nil && y >= top - 3 && wave > 0.45 ? snow ?? rgb : rgb) }
        }
    }

    /// The rocks and the floor.
    func rocks(_ r: inout Raster) {
        let s = stone
        for rock in Fight.rocks {
            let left = Int(rock.left), right = Int(rock.right), top = Int(rock.top)
            for x in left...right {
                let deep = min(4, 1 + min(x - left, right - x) * 2 / 5)
                for k in 1...deep { r.dot(x, top - k, k == 1 ? s.rim : (x + k).isMultiple(of: 5) ? s.deep : s.body) }
            }
        }
        for x in 0..<Raster.columns {
            r.dot(x, -1, s.rim)
            r.dot(x, -2, s.body)
            r.dot(x, -3, s.deep)
            r.dot(x, -4, s.deep)
        }
    }
}
