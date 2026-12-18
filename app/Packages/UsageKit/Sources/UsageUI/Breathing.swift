import SwiftUI

/// A looping 0…1 value for slow glows and pulses, redrawn `fps` times a second. SwiftUI's
/// `repeatForever` animations recompute the view on every display frame (120 a second on ProMotion)
/// for as long as the panel is open; a breath this slow looks the same at a fraction of that.
struct Breathing<Content: View>: View {
    enum Curve {
        /// Ease in and out to 1, then back: one leg takes `duration`.
        case reversing
        /// Ease out to 1, then start again from 0.
        case restarting
    }

    let active: Bool
    let duration: Double
    let curve: Curve
    var fps = 24.0
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / fps, paused: !active)) { context in
            content(active ? Self.value(at: context.date.timeIntervalSinceReferenceDate, duration: duration, curve: curve) : 0)
        }
    }

    static func value(at time: TimeInterval, duration: Double, curve: Curve) -> Double {
        switch curve {
        case .reversing:
            let t = (time / duration).truncatingRemainder(dividingBy: 2)
            let leg = t < 1 ? t : 2 - t
            return leg * leg * (3 - 2 * leg)
        case .restarting:
            let t = (time / duration).truncatingRemainder(dividingBy: 1)
            return 1 - (1 - t) * (1 - t)
        }
    }
}
