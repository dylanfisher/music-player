import Foundation

/// Calm from the forces, not the cap (ADR 0294). With soft limits on, the terms that slow the
/// flock for calm music, a build, a wind-down and the drop of a swell (the pace, with the calm
/// slowing in it, and the build's, swell's and wind-down's factors on the top speed) keep only
/// `topShare` of their cut on the top speed and give the rest to Force Scale, which weakens
/// every steering force in the kernel. Slow then comes from how the flock moves, and the top
/// speed is the ceiling, moving less with the music.
enum CalmForces {
    /// The share of the calm terms' cut, in stops, that stays on the top speed.
    static let topShare: Float = 1.0 / 3

    /// `direction`'s top speed with the calm terms' cut, `calming`, mostly taken off again,
    /// and its force scale, the panel's times what was taken off.
    @inline(never)
    static func apply(_ direction: inout Direction, calming: Float, base: TuningValues) {
        let forces = pow(max(calming, 1e-3), 1 - topShare)
        direction.topSpeed = clamped(.topSpeed, direction.topSpeed / forces)
        direction.forceScale = clamped(.forceScale, base.float(.forceScale) * forces)
    }

    private static func clamped(_ tune: Tune, _ value: Float) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}
