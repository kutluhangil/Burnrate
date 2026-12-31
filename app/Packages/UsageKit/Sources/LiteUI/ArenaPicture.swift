import Foundation

/// Paints a frame of the fight over the day's place.
struct ArenaPicture {
    /// A character's pictures, ready to stamp.
    private struct Cast {
        let puppet: Puppet
        let asleep: Sprite
        let fallen: Sprite
        let inks: Inks
        let color: UInt32
        let shade: UInt32

        init(_ tool: String) {
            let character = ToolCharacter.of(tool)
            puppet = Puppet(tool)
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
    static let gold: UInt32 = 0xDCB364
    static let white: UInt32 = 0xFFFBEF

    let place: ArenaPlace
    private let backdrop: Raster

    init(place: ArenaPlace) {
        self.place = place
        backdrop = place.backdrop()
    }

    func frame(of fight: Fight) -> Raster {
        var r = backdrop
        let tick = Int(fight.clock / 125)
        boss(&r, fight)
        cracks(&r, tick)
        scars(&r, fight)
        if place.ground == .ice { snowfall(&r, tick) }
        r.wash(0x08080E, 0.62 * fight.dimming)
        if let pillar = fight.pillar { fire(&r, pillar, fight) }
        for b in fight.fighters.sorted(by: { $0.move == nil && $1.move != nil }) { body(&r, b, fight) }
        if let u = fight.ultra {
            if u.skill == .timeStop { stopped(&r, u, fight) { body(&$0, u.by, fight) } } else { power(&r, u, fight) }
        }
        if fight.lava > 0 { lava(&r, fight.lava, tick) }
        raidLight(&r, fight)
        effects(&r, fight)
        if let h = fight.handover { flame(&r, h, fight) }
        if fight.party == nil { stores(&r, fight, tick) }
        let flash = fight.clock - fight.flashAt
        if flash < 260 { r.wash(0xFFF8E8, 0.26 * (1 - flash / 260)) }
        if let glass = fight.glass { crack(&r, glass, fight.clock) }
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
        let wins = fight.party.map { $0.team == b.team } ?? false
        let inks = inks(cast, b, fight, tick)
        if b.isDown || (fight.party != nil && !wins) { return fallen(&r, b, cast.fallen, inks, tick) }
        let isUp = corner.isAwake || b.owed > 0 || wins || b.isHeld || b.revenge != nil || fight.time - b.hurtAt < 260
            || fight.time < b.wokenUntil
        guard isUp else {
            let pose = Pose(sprite: cast.asleep, inks: inks, x: x, y: y, isFlipped: b.face < 0, margin: 0)
            r.stamp(pose.sprite, inks, x: x, y: y, isFlipped: pose.isFlipped)
            if b.number == 0 { regalia(&r, corner, pose, nil, isCrowned: corner.hasCrown) }
            if b.isGrounded { snore(&r, pose, Int(fight.clock / 600) + b.team * 3) }
            return
        }
        let (act, beat) = fight.act(of: b), frame = cast.puppet.frame(act, beat)
        let lift = wins ? [0, 3, 6, 6, 3, 0][(tick >> 1) % 6] : 0
        let pose = Pose(sprite: frame.sprite, inks: inks, x: x, y: y + lift, isFlipped: b.face < 0, margin: Puppet.margin)
        behind(&r, b, fight, pose, cast)
        r.stamp(pose.sprite, inks, x: pose.x - pose.margin, y: pose.y, isFlipped: pose.isFlipped)
        if corner.isRaging { steam(&r, pose, tick) }
        if fight.time < b.furyUntil || corner.isRaging { arcs(&r, pose, tick, corner.isRaging ? 0xFF8A7A : 0xFFF3D0) }
        if b.number == 0 { regalia(&r, corner, pose, frame, isCrowned: fight.party == nil ? corner.hasCrown : wins) }
        if b.health < 99.5 { health(&r, b, pose, cast.color) }
    }

    /// The colours it has now: paler for a sub-agent, red in a rage and white when hit.
    private func inks(_ cast: Cast, _ b: Fighter, _ fight: Fight, _ tick: Int) -> Inks {
        var inks = cast.inks
        if let dye = fight.corners[b.team].coat.dye(Int(fight.clock / 60)) { inks = inks.dyed(dye.color, dye.shade) }
        if b.number > 0 { inks = inks.tinted(0xFFFFFF, 0.26) }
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
        if hypot(b.vx, b.vy) > (fight.isWild(b) ? 30 : 95) { ghosts(&r, b, pose, cast.color) }
        if corner.hasAura, corner.isAwake { aura(&r, pose, tick) }
        let isLeader = b.number == 0 && corner.isAwake && fight.leader == b.team && fight.handover == nil
        if isLeader || fight.ultra?.by === b || fight.time < b.furyUntil { burn(&r, pose, cast.color, cast.shade, tick) }
        if corner.isRaging, corner.isAwake { burn(&r, pose, 0xF0453A, 0x8A1C1C, tick + 4) }
        if let foe = b.move?.foe, b.move?.kind == .special, fight.style(b.team) == .pull { beam(&r, pose, from: Int(foe.y), tick) }
    }

    /// Where a sprite is stamped.
    private struct Pose {
        let sprite: Sprite
        let inks: Inks
        /// The character's own corner; its sheet is wider by `margin` on both sides.
        let x, y: Int
        let isFlipped: Bool
        let margin: Int
    }

    private func ghosts(_ r: inout Raster, _ b: Fighter, _ pose: Pose, _ rgb: UInt32) {
        let inks = pose.inks.flat(rgb)
        for (i, at) in b.trail.dropFirst().prefix(4).enumerated() {
            r.stamp(pose.sprite, inks, x: Int(at.x.rounded()) - pose.margin, y: Int(at.y.rounded()), isFlipped: pose.isFlipped,
                    alpha: 0.34 - Double(i) * 0.07)
        }
    }

    /// A golden outline that breathes: a big model is at work.
    private func aura(_ r: inout Raster, _ pose: Pose, _ tick: Int) {
        let inks = pose.inks.flat(0xFFD873), alpha = 0.6 + 0.3 * sin(Double(tick) * 0.45)
        for (dx, dy) in [(-1, 0), (1, 0), (0, 1), (0, -1)] {
            r.stamp(pose.sprite, inks, x: pose.x - pose.margin + dx, y: pose.y + dy, isFlipped: pose.isFlipped, alpha: alpha)
        }
        let k = tick % 24
        r.dot(pose.x + (k * 5) % 15, pose.y + 2 + (k * 7) % 11, 0xFFF3D0)
    }

    /// The day's leader smoulders like the boss it is; so does whoever is in a rage or a fury.
    private func burn(_ r: inout Raster, _ pose: Pose, _ rgb: UInt32, _ shade: UInt32, _ tick: Int) {
        for k in 0..<14 {
            let rise = (tick + k * 5) % 11
            r.dot(Double(pose.x + (k * 5) % 14), Double(pose.y) + Double(rise) * 1.4 + Double(k % 3),
                  rise > 7 ? shade : k.isMultiple(of: 3) ? 0xFFF3D0 : rgb)
        }
    }

    private func steam(_ r: inout Raster, _ pose: Pose, _ tick: Int) {
        for k in 0..<3 {
            let rise = (tick + k * 4) % 12
            r.dot(pose.x + 3 + k * 4 + rise % 2, pose.y + 12 + rise / 2, rise > 7 ? 0x6A4A48 : 0xE0705A)
        }
    }

    /// Small lightning that jumps around the body.
    private func arcs(_ r: inout Raster, _ pose: Pose, _ tick: Int, _ rgb: UInt32) {
        guard tick % 5 < 3 else { return }
        var x = pose.x + (tick * 7) % 14, y = pose.y + 12
        for k in 0..<7 {
            r.dot(x, y, rgb)
            x += (tick + k * 3) % 3 - 1
            y -= 1 + (tick + k) % 2
        }
    }

    private func beam(_ r: inout Raster, _ pose: Pose, from low: Int, _ tick: Int) {
        for y in min(low, pose.y)..<max(pose.y, low) {
            for dx in 2...11 where (dx + y + tick).isMultiple(of: 3) { r.dot(pose.x + dx, y, 0x86CEAB) }
        }
    }

    /// Yesterday's crown, last week's belt or the level's; asleep there is no frame to say where they go.
    private func regalia(_ r: inout Raster, _ corner: Corner, _ pose: Pose, _ frame: Puppet.Frame?, isCrowned: Bool) {
        func side(_ x: Int, _ width: Int) -> Int { pose.x + (pose.isFlipped ? ToolCharacter.width - x - width : x) }
        if isCrowned {
            let crown = frame?.crown ?? Puppet.Crown(x: corner.tool == "claude" ? 7 : 4, y: 12)
            r.stamp(Self.crown, Self.common, x: side(crown.x, Self.crown.width), y: pose.y + crown.y)
        }
        let rank = Rank.of(corner.level)
        guard corner.hasBelt || rank != nil else { return }
        let belt = frame?.belt ?? Puppet.Belt(left: 3, right: 10, y: 3), width = belt.right - belt.left + 1
        let left = side(belt.left, width), middle = left + width / 2, y = pose.y + belt.y
        if !corner.hasBelt, let rank {
            // Tied in front, with an end that hangs down; the black one's is gold.
            for dx in 0..<width { r.dot(left + dx, y, rank.color) }
            r.dot(middle, y, Raster.mix(rank.color, 0xFFFFFF, 0.5))
            r.dot(middle, y - 1, rank == .black ? Self.gold : rank.color)
            return
        }
        for dx in 0..<width { r.dot(left + dx, y, dx.isMultiple(of: 3) ? 0xFFE9A8 : Self.gold) }
        for dx in -1...1 { for dy in -1...1 where dx != 0 || dy != 0 { r.dot(middle + dx, y + dy, 0xFFE9A8) } }
        r.dot(middle, y, 0xE0705A)
    }

    private func health(_ r: inout Raster, _ b: Fighter, _ pose: Pose, _ rgb: UInt32) {
        let left = Int((b.health / 10).rounded(.up))
        for k in 0..<10 { r.dot(pose.x + 2 + k, pose.y + 17, k < left ? (b.health <= 30 ? 0xE0705A : rgb) : 0x55565C) }
    }

    // MARK: Fire and sparks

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
    static func noise(_ x: Int, _ y: Int) -> Double {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Double((h ^ (h >> 16)) & 0xFF) / 255
    }

    private func effects(_ r: inout Raster, _ fight: Fight) {
        for m in fight.shots {
            let isRocket = fight.style(m.from.team) == .beam, rgb = isRocket ? fight.color(m.from.team) : 0xE88A4A
            r.disc(m.x, m.y, isRocket ? 1.5 : 2.4) { d, _, _ in d < 0.5 ? Self.white : rgb }
        }
        for smear in fight.smears { arc(&r, smear, fight.time) }
        for s in fight.sparks { r.dot(s.x, s.y, s.rgb) }
        for ring in fight.rings {
            let k = (fight.time - ring.start) / ring.length, radius = ring.radius * (1 - pow(1 - k, 3))
            let count = min(90, Int(radius * 5) + 1)
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi
                r.dot(ring.x + cos(a) * radius, ring.y + sin(a) * radius, i.isMultiple(of: 4) ? 0xFFF3D0 : ring.rgb, alpha: 1 - k)
            }
        }
        for star in fight.stars { self.star(&r, star, fight.time) }
        for bolt in fight.bolts { self.bolt(&r, bolt, fight.clock) }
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
