import Foundation

/// Paints a frame of the fight over the day's place.
struct ArenaPicture {
    /// A character's pictures, ready to stamp.
    private struct Cast {
        let frames: [Sprite]
        let asleep: Sprite
        let fallen: Sprite
        let inks: Inks
        let color: UInt32
        let shade: UInt32

        init(_ tool: String) {
            let character = ToolCharacter.of(tool)
            // Two steps and a blink every nineteenth: the pattern repeats after 38.
            frames = (0..<38).map { Sprite(character.working($0)) }
            asleep = Sprite(character.asleep)
            fallen = Self.onItsSide(character.asleep)
            inks = Inks(character.inks)
            color = character.color
            shade = character.shade
        }

        /// The character lying down, at most eleven rows high.
        private static func onItsSide(_ art: PixelArt) -> Sprite {
            let rows = art.rows.map(Array.init)
            let sides = (0..<ToolCharacter.width).map { x in String(rows.reversed().map { $0[x] }) }.filter { $0.contains { $0 != "." } }
            return Sprite(rows: sides.count > 11 ? sides.enumerated().filter { $0.offset % 5 != 2 }.map(\.element) : sides)
        }
    }

    private static let cast = Dictionary(uniqueKeysWithValues: LiteTools.providers.map { ($0, Cast($0)) })
    private static let crown = Sprite(rows: ["Y..Y..Y", "YY.Y.YY", "YYYYYYY"])
    private static let snore = Sprite(rows: ["GGGG", "..G.", ".G..", "GGGG"])
    private static let common = Inks(PixelArt.inks)
    private static let gold: UInt32 = 0xDCB364
    private static let white: UInt32 = 0xFFFBEF

    let place: ArenaPlace
    private let backdrop: Raster

    init(place: ArenaPlace) {
        self.place = place
        backdrop = place.backdrop()
    }

    func frame(of fight: Fight) -> Raster {
        var r = backdrop
        let tick = Int(fight.clock / 125)
        cracks(&r, tick)
        if place.ground == .ice { snowfall(&r, tick) }
        r.wash(0x08080E, 0.62 * fight.dimming)
        if let pillar = fight.pillar { fire(&r, pillar, fight) }
        for b in fight.fighters.sorted(by: { $0.move == nil && $1.move != nil }) { body(&r, b, fight) }
        if let u = fight.ultra { power(&r, u, fight) }
        if fight.lava > 0 { lava(&r, fight.lava, tick) }
        effects(&r, fight)
        if let h = fight.handover { flame(&r, h, fight) }
        let flash = fight.clock - fight.flashAt
        if flash < 260 { r.wash(0xFFF8E8, 0.26 * (1 - flash / 260)) }
        return r
    }

    // MARK: Ground

    private func cracks(_ r: inout Raster, _ tick: Int) {
        for x in 0..<Raster.columns where (x * 7 + (x >> 2) * 5) % 11 < 3 {
            r.dot(x, -2 - x % 2, (tick + x) % 9 < 5 ? place.stone.glow : place.stone.ember)
        }
    }

    private func snowfall(_ r: inout Raster, _ tick: Int) {
        for i in 0..<16 { r.dot((i * 29 + tick / 6 + i % 3) % Raster.columns, 70 - (i * 17 + tick / (2 + i % 2)) % 70, 0x7E8E9A) }
    }

    /// It covers the floor and the feet of whoever stands on it.
    private func lava(_ r: inout Raster, _ height: Double, _ tick: Int) {
        for x in 0..<Raster.columns {
            let top = Int(height + sin(Double(x) * 0.35 + Double(tick) * 0.35) * 0.9)
            for y in -Raster.floor..<max(top, 0) {
                let isBright = (x * 5 + y * 3 + tick) % 13 < 3
                r.dot(x, y, y == top - 1 ? 0xFFC46A : isBright ? 0xF08A4A : y > top - 4 ? 0xD8603F : 0xA8402F)
            }
        }
    }

    // MARK: Fighters

    private func body(_ r: inout Raster, _ b: Fighter, _ fight: Fight) {
        let corner = fight.corners[b.team]
        guard let cast = Self.cast[corner.tool] else { return }
        let x = Int(b.x.rounded()), y = Int(b.y.rounded()), tick = Int(fight.time / 90)
        let wins = fight.party.map { $0.team == b.team } ?? false, isHurt = fight.time - b.hurtAt < 260
        let inks = inks(cast, b, fight, tick)
        if b.isDown || (fight.party != nil && !wins) { return fallen(&r, b, cast.fallen, inks, tick) }
        let isUp = corner.isAwake || b.owed > 0 || isHurt || wins
        let step = tick + b.team + b.number, isMoving = abs(b.vx) > 12 || !b.isGrounded
        let sprite = isUp ? cast.frames[wrap(isMoving ? step : step >> 2, cast.frames.count)] : cast.asleep
        let lift = wins ? [0, 3, 6, 6, 3, 0][(tick >> 1) % 6] : 0
        let pose = Pose(sprite: sprite, inks: inks, x: x, y: y + lift, isFlipped: b.face < 0)
        behind(&r, b, fight, pose, cast)
        r.stamp(sprite, inks, x: pose.x, y: pose.y, isFlipped: pose.isFlipped)
        if corner.isRaging, isUp { steam(&r, pose, tick) }
        if fight.time - b.punchAt < 90 { fist(&r, b, pose, cast.color) }
        if b.number == 0 { regalia(&r, corner, pose, isCrowned: fight.party == nil ? corner.hasCrown : wins) }
        if isUp, b.health < 99.5 { health(&r, b, pose, cast.color) }
        if !isUp, b.isGrounded { snore(&r, pose, Int(fight.clock / 600) + b.team * 3) }
    }

    /// The colours it has now: paler for a sub-agent, red in a rage and white when hit.
    private func inks(_ cast: Cast, _ b: Fighter, _ fight: Fight, _ tick: Int) -> Inks {
        var inks = b.number == 0 ? cast.inks : cast.inks.tinted(0xFFFFFF, 0.26)
        if fight.corners[b.team].isRaging { inks = inks.tinted(0xE0202A, 0.55 + 0.15 * sin(Double(tick) * 0.9)) }
        return fight.time - b.hurtAt < 90 ? inks.flat(0xFFF6E8) : inks
    }

    private func fallen(_ r: inout Raster, _ b: Fighter, _ sprite: Sprite, _ inks: Inks, _ tick: Int) {
        let y = b.y.rounded()
        r.stamp(sprite, inks, x: Int(b.x.rounded()) + 1, y: Int(y))
        for k in 0..<3 {
            let a = Double(tick) * 0.4 + Double(k) * 2.1
            r.dot(b.center.x + cos(a) * 6, y + 13 + sin(a) * 1.6, Self.gold)
        }
    }

    private func snore(_ r: inout Raster, _ pose: Pose, _ beat: Int) {
        let z = beat % 8
        r.stamp(Self.snore, Self.common, x: min(pose.x + 11, Raster.columns - 8) + (z >> 2), y: pose.y + 9 + (z >> 1))
    }

    /// What shows around a character: its trail, the big model's aura, the leader's flame and the
    /// beam under a lifted foe.
    private func behind(_ r: inout Raster, _ b: Fighter, _ fight: Fight, _ pose: Pose, _ cast: Cast) {
        let corner = fight.corners[b.team], tick = Int(fight.time / 90)
        if hypot(b.vx, b.vy) > 95 { ghosts(&r, b, pose, cast.color) }
        if corner.hasAura, corner.isAwake { aura(&r, pose, tick) }
        let isLeader = b.number == 0 && corner.isAwake && fight.leader == b.team && fight.handover == nil
        if isLeader || fight.ultra?.by === b { burn(&r, pose, cast, tick) }
        if let foe = b.move?.foe, b.move?.kind == .special, fight.style(b.team) == .pull { beam(&r, pose, from: Int(foe.y), tick) }
    }

    /// Where a sprite is stamped.
    private struct Pose { let sprite: Sprite; let inks: Inks; let x, y: Int; let isFlipped: Bool }

    private func ghosts(_ r: inout Raster, _ b: Fighter, _ pose: Pose, _ rgb: UInt32) {
        let inks = pose.inks.flat(rgb)
        for (i, at) in b.trail.dropFirst().prefix(4).enumerated() {
            r.stamp(pose.sprite, inks, x: Int(at.x.rounded()), y: Int(at.y.rounded()), isFlipped: pose.isFlipped,
                    alpha: 0.34 - Double(i) * 0.07)
        }
    }

    /// A golden outline that breathes: a big model is at work.
    private func aura(_ r: inout Raster, _ pose: Pose, _ tick: Int) {
        let inks = pose.inks.flat(0xFFD873), alpha = 0.6 + 0.3 * sin(Double(tick) * 0.45)
        for (dx, dy) in [(-1, 0), (1, 0), (0, 1), (0, -1)] {
            r.stamp(pose.sprite, inks, x: pose.x + dx, y: pose.y + dy, isFlipped: pose.isFlipped, alpha: alpha)
        }
        let k = tick % 24
        r.dot(pose.x + (k * 5) % 15, pose.y + 2 + (k * 7) % 11, 0xFFF3D0)
    }

    /// The day's leader smoulders like the boss it is.
    private func burn(_ r: inout Raster, _ pose: Pose, _ cast: Cast, _ tick: Int) {
        for k in 0..<14 {
            let rise = (tick + k * 5) % 11
            r.dot(Double(pose.x + (k * 5) % 14), Double(pose.y) + Double(rise) * 1.4 + Double(k % 3),
                  rise > 7 ? cast.shade : k.isMultiple(of: 3) ? 0xFFF3D0 : cast.color)
        }
    }

    private func steam(_ r: inout Raster, _ pose: Pose, _ tick: Int) {
        for k in 0..<3 {
            let rise = (tick + k * 4) % 12
            r.dot(pose.x + 3 + k * 4 + rise % 2, pose.y + 12 + rise / 2, rise > 7 ? 0x6A4A48 : 0xE0705A)
        }
    }

    private func fist(_ r: inout Raster, _ b: Fighter, _ pose: Pose, _ rgb: UInt32) {
        for k in 0..<4 { for j in 0..<2 { r.dot(pose.x + (b.face > 0 ? 13 + k : -k), pose.y + 5 + j, k > 1 ? 0xF2EEE6 : rgb) } }
    }

    private func beam(_ r: inout Raster, _ pose: Pose, from low: Int, _ tick: Int) {
        for y in min(low, pose.y)..<max(pose.y, low) {
            for dx in 2...11 where (dx + y + tick).isMultiple(of: 3) { r.dot(pose.x + dx, y, 0x86CEAB) }
        }
    }

    /// Yesterday's crown and last week's belt.
    private func regalia(_ r: inout Raster, _ corner: Corner, _ pose: Pose, isCrowned: Bool) {
        if isCrowned {
            let left = corner.tool == "claude" ? (pose.isFlipped ? 0 : 7) : 4
            r.stamp(Self.crown, Self.common, x: pose.x + left, y: pose.y + 12)
        }
        guard corner.hasBelt else { return }
        let sprite = pose.sprite, row = sprite.height - 4
        let lit = (0..<sprite.width).filter { pose.inks[sprite.cells[row * sprite.width + $0]] != nil }
            .map { pose.isFlipped ? sprite.width - 1 - $0 : $0 }
        guard let left = lit.min(), let right = lit.max() else { return }
        for dx in left...right { r.dot(pose.x + dx, pose.y + 3, dx.isMultiple(of: 3) ? 0xFFE9A8 : Self.gold) }
        let middle = pose.x + (left + right) / 2
        for dx in 0...2 { for dy in 2...4 where dx != 1 || dy != 3 { r.dot(middle - 1 + dx, pose.y + dy, 0xFFE9A8) } }
        r.dot(middle, pose.y + 3, 0xE0705A)
    }

    private func health(_ r: inout Raster, _ b: Fighter, _ pose: Pose, _ rgb: UInt32) {
        let left = Int((b.health / 10).rounded(.up))
        for k in 0..<10 { r.dot(pose.x + 2 + k, pose.y + 16, k < left ? (b.health <= 30 ? 0xE0705A : rgb) : 0x55565C) }
    }

    // MARK: Power

    private func power(_ r: inout Raster, _ u: Fight.Ultra, _ fight: Fight) {
        let since = fight.time - u.start, rgb = fight.color(u.by.team), hot = Raster.mix(rgb, 0xFFFFFF, 0.55)
        // The flicker comes from the time, so a frame drawn again is the same.
        let flick = abs(sin(fight.time * 0.7))
        func shell(_ d: Double, _ x: Int, _ y: Int) -> UInt32? {
            d < 0.45 ? Self.white : d < 0.72 ? hot : (x * 7 + y * 5 + Int(fight.time / 40)) % 7 == 0 ? nil : rgb
        }
        switch fight.style(u.by.team) {
        case .fire:
            guard since < Fight.impact(.fire) else { return }
            let k = max(0, (since - Fight.charge) / (Fight.impact(.fire) - Fight.charge)), q = k * k
            let x = u.heart.x + (u.aim.x - u.heart.x) * q, y = u.heart.y + (u.aim.y - u.heart.y) * q
            r.disc(x, y, 2 + min(1, since / 1000) * 9 + flick, shell)
        case .beam:
            if since < Fight.charge {
                r.disc(u.heart.x, u.heart.y, 1 + since / 1000 * 5 + flick, shell)
            } else if since < 1850 {
                ray(&r, u, since, flick, shell)
                r.disc(u.heart.x, u.heart.y, 8 + flick * 2, shell)
            }
        case .pull:
            guard since < Fight.impact(.pull) else { return }
            let radius = 2 + min(1, since / 1500) * 9
            for arm in 0..<4 {
                for k in 0..<34 {
                    let a = Double(arm) * 1.57 + Double(k) * 0.13 - fight.time / 130, d = radius + Double(k) * 0.8
                    r.dot(u.heart.x + cos(a) * d, u.heart.y + sin(a) * d * 0.72, k < 9 ? Self.white : k < 20 ? hot : rgb)
                }
            }
            r.disc(u.heart.x, u.heart.y, radius) { d, _, _ in d > 0.82 ? 0xB48CF0 : 0x08080C }
        }
    }

    /// Whole dots around the beam's line, each painted once.
    private func ray(_ r: inout Raster, _ u: Fight.Ultra, _ since: Double, _ flick: Double, _ shell: (Double, Int, Int) -> UInt32?) {
        let dx = u.aim.x - u.heart.x, dy = u.aim.y - u.heart.y, length = max(hypot(dx, dy), 1)
        let far = (since - Fight.charge) * 1.2, half = (since > 1600 ? (1850 - since) / 250 : 1) * (6 + flick * 1.6)
        guard half > 0 else { return }
        for y in 0...Int(Fight.top) {
            for x in 0..<Raster.columns {
                let rx = Double(x) - u.heart.x, ry = Double(y) - u.heart.y, along = (rx * dx + ry * dy) / length
                guard along >= 0, along <= far else { continue }
                let off = abs(rx * dy - ry * dx) / length / half
                if off <= 1, let rgb = shell(off, x, y) { r.dot(x, y, rgb) }
            }
        }
    }

    private func fire(_ r: inout Raster, _ pillar: Fight.Pillar, _ fight: Fight) {
        let k = (fight.time - pillar.start) / 600, half = 11 * (1 - k * 0.7), reach = Int(half.rounded(.up)), beat = Int(fight.time / 45)
        for y in 0..<66 {
            for dx in -reach...reach {
                let noise = Self.noise(dx, y - beat), d = Double(abs(dx)) / half + noise * 0.35
                if d < 1, noise > k * 0.7 { r.dot(Int(pillar.x) + dx, y, d < 0.35 ? Self.white : d < 0.65 ? Self.gold : 0xE8915A) }
            }
        }
    }

    /// 0…1, the same for the same dot.
    private static func noise(_ x: Int, _ y: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Double((h ^ (h >> 16)) & 0xFF) / 255
    }

    private func effects(_ r: inout Raster, _ fight: Fight) {
        for m in fight.shots {
            let isRocket = fight.style(m.from.team) == .beam, rgb = isRocket ? fight.color(m.from.team) : 0xE88A4A
            r.disc(m.x, m.y, isRocket ? 1.5 : 2.4) { d, _, _ in d < 0.5 ? Self.white : rgb }
        }
        for s in fight.sparks { r.dot(s.x, s.y, s.rgb) }
        for ring in fight.rings {
            let k = (fight.time - ring.start) / ring.length, radius = ring.radius * (1 - pow(1 - k, 3))
            let count = min(90, Int(radius * 5) + 1)
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi
                r.dot(ring.x + cos(a) * radius, ring.y + sin(a) * radius, i.isMultiple(of: 4) ? 0xFFF3D0 : ring.rgb, alpha: 1 - k)
            }
        }
    }

    /// The leader's flame crosses over in an arc.
    private func flame(_ r: inout Raster, _ h: Fight.Handover, _ fight: Fight) {
        guard let from = fight.head(h.from), let to = fight.head(h.to) else { return }
        let p = min(1, (fight.clock - h.start) / Fight.handoverLength), rgb = Raster.mix(fight.color(h.from), fight.color(h.to), p)
        for k in 0..<9 {
            let q = max(0, p - Double(k) * 0.025), arc = sin(q * .pi) * 14
            let x = from.center.x + (to.center.x - from.center.x) * q, y = from.center.y + (to.center.y - from.center.y) * q + arc
            r.disc(x, y, max(1, 4.2 - Double(k) * 0.4)) { d, _, _ in k == 0 && d < 0.6 ? Self.white : d < 0.5 ? 0xFFF3D0 : rgb }
        }
    }
}
