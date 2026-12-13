import Choreography
import Foundation

/// The pulse's breath as `FlockUniforms.pulse` z and w hold it (ADR 0327, rule 17): the
/// flock's scale follows `depth · size · cos 2π(phase + lead)`, most out `lead` of a beat
/// before the beat, and each step gives a particle the change of that scale's speed, times its
/// position, an acceleration out from the center in proportion to the distance and then back,
/// which the flock's own forces answer. Once a beat, where the kick's wave is a ring on a hit.
struct PulseBreath {
    /// How far the flock swings out and in at size 1, a share of each particle's distance.
    static let depth: Float = 0.03
    /// How far before the beat it is most out, in beats.
    static let lead: Float = 0.08

    /// The scale's speed at the last step, per second.
    private var lastSpeed: Float = 0

    /// The lanes for a step of `dt` with `breath` (`Direction.breath`): z the acceleration
    /// per unit of distance from the center, w the speed per unit of distance, which passes
    /// the top speed. Both 0 with no breath, which the steer pass skips.
    mutating func uniform(breath: SIMD3<Float>, dt: Float) -> SIMD2<Float> {
        guard breath.x > 0, breath.z > 0 else {
            lastSpeed = 0
            return .zero
        }
        let turn = 2 * Float.pi
        let speed = -Self.depth * breath.x * turn / breath.z * sin(turn * (breath.y + Self.lead))
        let change = dt > 0 ? (speed - lastSpeed) / dt : 0
        if dt > 0 { lastSpeed = speed }
        return SIMD2(change, speed)
    }
}
