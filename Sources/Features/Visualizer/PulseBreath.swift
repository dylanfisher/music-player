import Choreography
import Foundation

/// The pulse's breath as `FlockUniforms.breath` holds it (ADR 0357, rule 17): on each beat the
/// body swells out from its center by `depth` of each particle's distance, over the first
/// `swell` of the beat, and settles back over the rest, by a force in proportion to the
/// distance, so the whole flock beats like a heart. It never draws in past where it rests, so
/// a calm flock covers no less of the frame than with no breath, and adds no light: where the
/// body swells it thins and dims, where it settles it gathers and brightens, the light
/// following the density. Once a beat and soft, where the kick's wave is a ring on a hit.
struct PulseBreath {
    /// How far the body swells at size 1, a share of each particle's distance from the center.
    static let depth: Float = 0.05
    /// The share of a beat the swell rises over from the beat; it settles over the rest.
    static let swell = Director.breathSwell
    /// A beat shorter than this, in seconds, swells less, in proportion, so the swell's speed,
    /// which lights the body, is never faster than a beat this long's: on a clock locked at
    /// 180 BPM a whole swell lit the body in a flash each beat.
    static let slowest: Float = 0.6

    /// How far the body has swelled for `breath` (`Direction.breath`, its size, phase, beat
    /// and the pulse's period's depth, ADR 0429), a share of each particle's distance from the
    /// center.
    static func swelled(_ breath: SIMD4<Float>) -> Float {
        depth * max(breath.x, 0) * min(max(breath.z, 0) / slowest, 1) * max(breath.w, 0)
            * shape(phase: breath.y)
    }

    /// The swell over the beat's `phase`, 0 at rest on the beat to 1 at its most.
    static func shape(phase: Float) -> Float {
        let place = phase - phase.rounded(.down)
        let x = place < swell ? place / swell : 1 - (place - swell) / (1 - swell)
        return x * x * (3 - 2 * x)
    }

    /// The swell at the last step, and its rate over it, which the next step's acceleration
    /// changes.
    private var last: Float = 0
    private var lastRate: Float = 0

    /// The lanes for `breath` (`Direction.breath`, its size, phase, beat and depth) over a step of
    /// `dt` seconds, given way to the share of the flock a field form holds, `giveWay`
    /// (`FlockOrganicMotion.share`): a swell from the world's center fights a form's own
    /// framing, and a tunnel seen from inside lost a hundredth of the frame to it: x the acceleration out from the center per unit of distance, so a free
    /// particle follows the swell exactly, y the swell's rate over the step per unit of
    /// distance, for the speed it adds past the top speed; z and w unused. All 0 with no
    /// breath, which the steer pass skips.
    mutating func uniform(breath: SIMD4<Float>, giveWay: Float, dt: Float) -> SIMD4<Float> {
        let swelled = Self.swelled(breath) * (1 - min(max(giveWay, 0), 1))
        guard dt > 0, swelled > 0 || last > 0 || lastRate != 0 else { return .zero }
        let rate = (swelled - last) / dt
        let pushed = (rate - lastRate) / dt
        (last, lastRate) = (swelled, rate)
        return SIMD4(pushed, rate, 0, 0)
    }

    static let source = """
        // What a build and the beat do to `p` together: the acceleration of the build's rise
        // (ADR 0325), the drop's throw (ADR 0325), the breath's swell out from the center
        // (ADR 0357) and, if `sparkled`, the hat's jolt (ADR 0326) in xyz, and in w the speed
        // the drop's throw lets past the top speed (ADR 0387); `glow` is raised by the hat's
        // light.
        static float4 buildAndBreath(
            float3 p, uint identity, float sparkled, constant FlockUniforms &u,
            thread float &glow
        ) {
            float4 shaped = float4(u.breath.x * p, 0.0);
            if (u.pulse.x > 0.0) shaped.xyz += risePull(p, identity, u);
            if (u.release.x > 0.0) shaped += releaseThrow(p, identity, u);
            if (sparkled > 0.0) {
                shaped.xyz += hatJolt(identity, u);
                glow = max(glow, u.hat.z);
            }
            return shaped;
        }

        """
}
