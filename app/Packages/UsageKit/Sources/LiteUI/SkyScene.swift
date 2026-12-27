import Foundation

/// The inks of the sky. A dot holds one; later parts of the scene draw over earlier ones.
enum SkyLayer: CaseIterable, Sendable {
    case off, glow, star, moonDark, moon, sun, ray, bird, rain, bolt, cloud, cloudDark, wind, skyline, horizon
}

/// What the sky shows, whatever its size. Amounts run 0–1.
///
/// The scene is a SwiftUI port of the "Weather" widget by @vijayksingh on 21st.dev, with the hills
/// on the horizon replaced by the usage of the last 24 hours.
struct Sky: Sendable, Equatable {
    struct Cloud: Sendable, Equatable {
        /// The centre, across and down to the horizon, and the half-width in dots.
        var x: Double
        var y: Double
        var size: Double
        var dark = false
    }

    var clouds: [Cloud] = []
    /// The clouds hide the sun, the moon and the stars.
    var overcast = false
    var rain = 0.0
    var thunder = false
    var wind = 0.0
    var birds = 0

    static let sunrise = 7.5
    static let sunset = 19.5

    static func isDay(_ hour: Double) -> Bool { (sunrise...sunset).contains(wrap(hour, 24)) }

    /// The moon's age on a date, 0–1 (0 new, 0.5 full).
    static func moonAge(_ date: Date) -> Double {
        let fullMoon = 1_790_441_340.0 // 26 September 2026, 16:49 UTC
        return wrap((date.timeIntervalSince1970 - fullMoon) / 86400 / 29.530589 + 0.5, 1)
    }
}

/// The remainder that is never negative.
func wrap(_ v: Double, _ n: Double) -> Double {
    let r = v.truncatingRemainder(dividingBy: n)
    return r < 0 ? r + n : r
}

func wrap(_ v: Int, _ n: Int) -> Int { ((v % n) + n) % n }

/// One frame of the dot-matrix sky.
struct SkyScene {
    static let cols = 46
    static let rows = 28
    /// The horizon's row; the ground below it is left for the numbers.
    static let ground = 21
    /// The tallest bar of the skyline.
    static let skylineRows = 6

    private(set) var dots: [SkyLayer] = Array(repeating: .off, count: cols * rows)

    subscript(x: Int, y: Int) -> SkyLayer { dots[y * Self.cols + x] }

    /// `skyline` holds the last 24 hours as shares of the busiest, oldest first.
    init(sky: Sky, hour: Double, moonAge: Double, skyline: [Double], tick: Int) {
        let hour = wrap(hour, 24)
        let clouds = Self.place(sky, tick: tick)
        if !sky.overcast {
            if Sky.isDay(hour) {
                drawDay(sky, progress: (hour - Sky.sunrise) / (Sky.sunset - Sky.sunrise), tick: tick)
            } else {
                drawNight(progress: wrap(hour - Sky.sunset, 24) / (24 - (Sky.sunset - Sky.sunrise)), moonAge: moonAge, tick: tick)
            }
        }
        if sky.rain > 0 { drawRain(sky, clouds, tick: tick) }
        if sky.thunder { drawBolt(clouds, tick: tick) }
        for cloud in clouds { draw(cloud) }
        if sky.wind > 0.3 { drawGusts(sky.wind, tick: tick) }
        drawSkyline(skyline)
    }

    private struct PlacedCloud {
        let x: Int
        let y: Int
        let half: Int
        let ink: SkyLayer
    }

    private mutating func put(_ x: Int, _ y: Int, _ layer: SkyLayer) {
        guard x >= 0, y >= 0, x < Self.cols, y < Self.ground else { return }
        dots[y * Self.cols + x] = layer
    }

    private mutating func put(_ x: Double, _ y: Double, _ layer: SkyLayer) {
        put(Int(x.rounded()), Int(y.rounded()), layer)
    }

    /// Where the sun or the moon stands on its arc.
    private func arc(_ t: Double) -> (x: Int, y: Int) {
        let x = 3 + t * Double(Self.cols - 7)
        let y = Double(Self.ground - 1) - sin(.pi * t) * Double(Self.ground - 8)
        return (Int(x.rounded()), Int(y.rounded()))
    }

    private mutating func drawDay(_ sky: Sky, progress t: Double, tick: Int) {
        if t < 0.1 || t > 0.9 { // dawn and dusk warm the horizon
            for y in (Self.ground - 4)..<Self.ground {
                for x in 0..<Self.cols where (x + y).isMultiple(of: 2) && (y >= Self.ground - 2 || x.isMultiple(of: 4)) {
                    put(x, y, .glow)
                }
            }
        }
        let radius = 3.5
        let sun = arc(t)
        for dx in -4...4 {
            for dy in -4...4 where Double(dx * dx + dy * dy) <= radius * radius + 0.3 { put(sun.x + dx, sun.y + dy, .sun) }
        }
        let straight = [(0.0, -1.0), (0, 1), (-1, 0), (1, 0)]
        let slanted = [(-0.72, -0.72), (0.72, -0.72), (-0.72, 0.72), (0.72, 0.72)]
        for (dx, dy) in wrap(tick, 4) < 2 ? straight : slanted {
            for reach in [radius + 1.6, radius + 2.6] {
                put(Double(sun.x) + dx * reach, Double(sun.y) + dy * reach, .ray)
            }
        }
        for b in 0..<sky.birds {
            let x = wrap(Self.cols * 11 / 20 + b * 7 + tick / 2, Self.cols + 4) - 2
            let y = 6 + b * 3
            let wing = tick.isMultiple(of: 2) ? y - 1 : y
            put(x - 1, wing, .bird)
            put(x, y, .bird)
            put(x + 1, wing, .bird)
        }
    }

    private mutating func drawNight(progress t: Double, moonAge age: Double, tick: Int) {
        for s in 0..<14 where wrap(tick + s * 3, 9) != 0 { // each star blinks off for a frame
            put(wrap(s * 17 + 5, Self.cols), wrap(s * 7 + 1, Self.ground - 4), .star)
        }
        let radius = 3.2
        let moon = arc(t)
        let edge = cos(age * 2 * .pi) // where the shadow's edge crosses the disc
        for dx in -4...4 {
            for dy in -4...4 where Double(dx * dx + dy * dy) <= radius * radius + 0.4 {
                let nx = Double(dx) / radius
                put(moon.x + dx, moon.y + dy, (age < 0.5 ? nx >= edge : nx <= -edge) ? .moon : .moonDark)
            }
        }
    }

    private static func place(_ sky: Sky, tick: Int) -> [PlacedCloud] {
        let drift = Double(tick) * (0.25 + sky.wind * 0.7)
        return sky.clouds.map { c in
            let half = max(2, Int(c.size.rounded()))
            let x = wrap(Int((c.x * Double(cols) + drift).rounded()), cols + 2 * half + 4) - half - 2
            return PlacedCloud(x: x, y: Int((c.y * Double(ground)).rounded()), half: half, ink: c.dark ? .cloudDark : .cloud)
        }
    }

    private mutating func drawRain(_ sky: Sky, _ clouds: [PlacedCloud], tick: Int) {
        let pour = sky.rain > 0.7
        for c in clouds {
            for x in (c.x - c.half + 1)...(c.x + c.half - 1) where pour || x.isMultiple(of: 2) {
                for y in (c.y + 2)..<Self.ground where wrap(y - tick * (pour ? 2 : 1) + x * 3, 4) == 0 {
                    put(x - (pour || sky.wind > 0.4 ? wrap(y, 2) : 0), y, .rain)
                }
            }
        }
    }

    /// Two flashes every 18 frames (3 seconds).
    private mutating func drawBolt(_ clouds: [PlacedCloud], tick: Int) {
        let beat = wrap(tick, 18)
        guard beat == 0 || beat == 2, let c = clouds.dropFirst().first ?? clouds.first else { return }
        var x = c.x
        for (step, y) in ((c.y + 2)..<Self.ground).enumerated() {
            x += wrap(step, 6) < 3 ? -1 : 1
            put(x, y, .bolt)
            put(x + 1, y, .bolt)
        }
    }

    private mutating func draw(_ c: PlacedCloud) {
        for x in (c.x - c.half + 1)...(c.x + c.half - 1) { put(x, c.y + 1, c.ink) }
        for x in (c.x - c.half)...(c.x + c.half) { put(x, c.y, c.ink) }
        for x in (c.x - c.half + 1)...(c.x + c.half - 2) { put(x, c.y - 1, c.ink) }
        for x in (c.x - 1)...(c.x + 2) { put(x, c.y - 2, c.ink) }
        for x in [c.x - c.half + 2, c.x - c.half + 3] { put(x, c.y - 2, c.ink) }
        for x in [c.x, c.x + 1] { put(x, c.y - 3, c.ink) }
    }

    private mutating func drawGusts(_ wind: Double, tick: Int) {
        for g in 0..<Int((wind * 8).rounded()) {
            let y = 2 + wrap(g * 5, Self.ground - 4), length = 3 + g % 3
            let x = wrap(g * 17 + tick * 2, Self.cols + 8) - 4
            for k in 0..<length { put(x + k, y, .wind) }
            put(x + length, y - 1, .wind)
        }
    }

    private mutating func drawSkyline(_ shares: [Double]) {
        for x in 0..<Self.cols {
            if !shares.isEmpty {
                let share = min(max(shares[x * shares.count / Self.cols], 0), 1)
                let height = share > 0 ? max(1, Int((share * Double(Self.skylineRows)).rounded())) : 0
                for y in (Self.ground - height)..<Self.ground { put(x, y, .skyline) }
            }
            dots[Self.ground * Self.cols + x] = .horizon
        }
    }
}
