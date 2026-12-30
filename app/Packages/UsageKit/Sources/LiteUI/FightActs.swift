import Foundation

/// What a fighter's body does at a moment, read from how it moves.
extension Fight {
    /// The act and which of its pictures.
    func act(of b: Fighter) -> (act: Act, beat: Int) {
        let step = Int(time / 90) + b.team + b.number
        if let party { return (party.team == b.team ? .cheer : .hurt, Int(clock / 170) + b.number) }
        if let gesture = b.gesture { return (gesture.act, gesture.act == .tumble ? turn(b) : step) }
        if b.isHeld { return (.dangle, step) }
        if time - b.hurtAt < 260 || time < b.stunUntil {
            let isFlying = !b.isGrounded && hypot(b.vx, b.vy) > 85
            return isFlying ? (.tumble, turn(b)) : time - b.hurtAt < 420 ? (.hurt, 0) : (rest(b), step >> 2)
        }
        if style(b.team) == .pull { return (.hover, b.vx * b.face > 22 ? 2 : b.vx * b.face < -22 ? 0 : 1) }
        if !b.isGrounded { return b.vy > 10 ? (.leap, 0) : (.fall, step) }
        // The feet keep pace with the ground.
        if abs(b.vx) > 12 { return (.run, Int(b.x * b.face / 3.2)) }
        return (.idle, step >> 1)
    }

    private func rest(_ b: Fighter) -> Act { b.isGrounded ? .idle : .fall }
    private func turn(_ b: Fighter) -> Int { Int(time / 65) * (b.face > 0 ? -1 : 1) }
}
