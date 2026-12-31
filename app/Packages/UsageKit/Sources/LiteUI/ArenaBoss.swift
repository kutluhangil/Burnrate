import Foundation

/// Paints the week's boss behind the fight, and the light it and the tools throw at each other.
extension ArenaPicture {
    /// How much of it shows while it only watches.
    private static let shadow = 0.34

    func boss(_ r: inout Raster, _ fight: Fight) {
        guard let boss = fight.boss, fight.isBossUp, fight.party == nil else { return }
        let figure = BossFigure.of(boss.kind), pose = pose(fight), presence = presence(fight)
        r.wash(0x08080E, 0.3 * presence)
        var scene = r
        figure.paint(&scene, pose)
        r.blend(scene, Self.shadow + (1 - Self.shadow) * presence)
        // It blinks now and then.
        if fight.raid != nil || fight.clock.truncatingRemainder(dividingBy: 4200) > 160 {
            for eye in figure.eyes {
                r.dot(Int(Fight.bossX) + eye.x + pose.sway, eye.y - pose.breath - pose.sink, figure.glow, alpha: 0.6 + 0.4 * presence)
            }
        }
        place.rocks(&r)
        if pose.sink == 0 { bar(&r, fight.bossHealth, 0.55 + 0.45 * presence) }
    }

    /// 0 while it watches, 1 in a raid.
    private func presence(_ fight: Fight) -> Double {
        guard let raid = fight.raid else { return 0 }
        let left = raid.gather + Fight.raidImpact + Fight.bossRetreat - fight.time
        return min(1, (fight.time - raid.start) / (Fight.raidEntry * 0.6), raid.isLast ? 1 : max(0, left / Fight.bossRetreat))
    }

    private func pose(_ fight: Fight) -> BossFigure.Pose {
        var pose = BossFigure.Pose(breath: sin(fight.clock / 520) > 0 ? 1 : 0)
        guard let raid = fight.raid else { return pose }
        let since = fight.time - raid.start
        if since < Fight.raidEntry { (pose.left, pose.right) = (.raised, .raised) }
        if let blow = raid.blow, blow.isStamp {
            let arm: BossFigure.Arm = blow.hasLanded ? .struck : .raised
            (pose.left, pose.right) = fight.time - blow.start < 1100 ? (arm, arm) : (.down, .down)
        }
        if fight.time - raid.hurtAt < 70 { pose.sway = Int(fight.time / 45).isMultiple(of: 2) ? 1 : -1 }
        if fight.time - raid.litAt < 70 { pose.flash = 0.3 }
        let fallen = fight.time - raid.gather - Fight.raidImpact
        if raid.isLast, fallen > 0 {
            (pose.left, pose.right) = (.raised, .raised)
            pose.sway = Int(fight.time / 60).isMultiple(of: 2) ? 1 : -1
            pose.flash = Int(fight.time / 100).isMultiple(of: 5) ? 0.55 : 0 // twice a second: its body is a quarter of the screen
            pose.sink = Int(pow(min(1, max(0, (fallen - 500) / (Fight.bossFall - 700))), 1.6) * 62)
        }
        return pose
    }

    /// The week's goal, as far as it is not reached yet.
    private func bar(_ r: inout Raster, _ health: Double, _ alpha: Double) {
        let width = 31, left = Int(Fight.bossX) - width / 2, lit = health > 0 ? max(1, Int((health * Double(width)).rounded(.up))) : 0
        for x in -1...width { for y in 59...62 { r.dot(left + x, y, 0x111114, alpha: alpha) } }
        for x in 0..<width { for y in 60...61 { r.dot(left + x, y, x < lit ? (y == 61 ? 0xF0705F : 0xD0453A) : 0x3C3C42, alpha: alpha) } }
    }

    // MARK: Light

    func raidLight(_ r: inout Raster, _ fight: Fight) {
        guard let raid = fight.raid, let boss = fight.boss else { return }
        if let blow = raid.blow, !blow.isStamp { gaze(&r, blow, fight, BossFigure.of(boss.kind).glow) }
        let since = fight.time - raid.gather
        guard since > 0, since < Fight.raidImpact + 220 else { return }
        beams(&r, fight, since)
    }

    /// Its eyes flare up, then the look runs over the floor.
    private func gaze(_ r: inout Raster, _ blow: Fight.BossBlow, _ fight: Fight, _ rgb: UInt32) {
        let since = fight.time - blow.start
        if since < Fight.gazeAt {
            r.disc(Fight.bossX, Fight.bossEye - 1, 1 + since / Fight.gazeAt * 5) { d, x, y in
                d < 0.4 ? Self.white : (x + y + Int(fight.time / 40)).isMultiple(of: 2) ? rgb : nil
            }
        } else if since < Fight.gazeEnd {
            let x = fight.gazeX(blow, since), low = fight.ground
            for dx in [-2.0, 2] { r.line(Fight.bossX + dx / 2, Fight.bossEye - 1, x + dx, low, rgb, alpha: 0.75) }
            for dx in [-1.0, 0, 1] { r.line(Fight.bossX + dx / 2, Fight.bossEye - 1, x + dx, low, dx == 0 ? Self.white : 0xFFF3D0) }
            r.disc(x, low + 1, 4) { d, _, _ in d < 0.5 ? Self.white : rgb }
        }
    }

    /// A beam from everyone who lined up, all into its heart.
    private func beams(_ r: inout Raster, _ fight: Fight, _ since: Double) {
        let team = fight.fighters.filter { $0.gesture?.act == .cast || $0.gesture?.act == .windUp }
        guard !team.isEmpty else { return }
        let far = min(1, max(0, (since - Fight.raidCharge) / 160)), fade = since > Fight.raidImpact ? 0.5 : 1
        for b in team {
            let x = b.center.x + b.face * 9, y = b.center.y, rgb = fight.color(b.team)
            r.disc(x, y, min(3.5, 1 + since / 300)) { d, _, _ in d < 0.5 ? Self.white : rgb }
            guard far > 0 else { continue }
            let toX = x + (Fight.bossX - x) * far, toY = y + (Fight.bossHeart - y) * far
            for dy in -2...2 {
                r.line(x, y + Double(dy), toX, toY + Double(dy), abs(dy) == 2 ? rgb : dy == 0 ? Self.white : 0xFFF3D0, alpha: fade)
            }
        }
        guard far >= 1 else { return }
        let grown = min(1, (since - Fight.raidCharge) / (Fight.raidImpact - Fight.raidCharge))
        r.disc(Fight.bossX, Fight.bossHeart, 4 + grown * 9) { d, x, y in
            d < 0.55 ? Self.white : (x * 7 + y * 5 + Int(fight.time / 40)) % 5 == 0 ? nil : d < 0.8 ? 0xFFF3D0 : Self.gold
        }
    }
}
