import Choreography
import Foundation

/// The pulse's breath as `FlockUniforms.breath` holds it (ADR 0327, rule 17): once a beat a
/// soft front travels out from the center through the body, reaching its edge `lead` of a beat
/// before the beat. What it passes glows, and is pulled a little toward it, what is ahead of it
/// back and what is behind it on, so the flock's light and density breathe along the front
/// while its mean radius stays and nothing thins. The front's place wavers with the way out from
/// the center, so it is no drawn sphere. Once a beat, slow and soft, where the kick's wave is a
/// ring on a hit.
enum PulseBreath {
    /// How far before the beat the front reaches the edge, in beats.
    static let lead: Float = 0.08
    /// The front's width, a share of the reach.
    static let width: Float = 0.12
    /// How much its band glows, as the kick's wave glows, at size 1.
    static let light: Float = 1.2
    /// Its pull toward the front at size 1, a band's width out, in units a second squared.
    static let pull: Float = 3

    /// The lanes for `breath` (`Direction.breath`): x the front's place as a share of the
    /// reach, 0 at the center to 1 at the edge; y its size, which fades in from the center
    /// and out at the edge; z its light and w its pull. All 0 with no breath, which the steer
    /// pass skips.
    static func uniform(breath: SIMD3<Float>) -> SIMD4<Float> {
        guard breath.x > 0 else { return .zero }
        let place = breath.y + lead
        let front = place - place.rounded(.down)
        return SIMD4(front, breath.x * sin(Float.pi * front), light, pull)
    }

    static let source = """
        // The beat's breath at `p` (ADR 0327): xyz the pull toward its front, which travels
        // out from the center once a beat, and w its glow, both in a soft band about it.
        static float4 breathFront(float3 p, constant FlockUniforms &u) {
            float r = length(p);
            float3 way = p / max(r, 1e-4);
            float waver = 1.0 + 0.15 * sin(3.1 * way.x + 2.3 * way.y + 1.7 * way.z
                                           + 6.2831853 * u.breath.x);
            float reach = u.reach.x * waver;
            float across = (r - u.breath.x * reach) / (\(width) * reach);
            float band = u.breath.y * exp(-across * across);
            return float4(-u.breath.w * band * across * way, u.breath.z * band);
        }

        // What a build and the beat do to `p` together: the acceleration of the build's rise
        // (ADR 0325), the drop's throw (ADR 0325), the breath's pull and, if `sparkled`, the
        // hat's jolt (ADR 0326); `glow` is raised by the breath's and the hat's light.
        static float3 buildAndBreath(
            float3 p, uint identity, float sparkled, constant FlockUniforms &u,
            thread float &glow
        ) {
            float4 shaped = u.breath.y > 0.0 ? breathFront(p, u) : float4(0.0);
            if (u.pulse.x > 0.0) shaped.xyz += risePull(p, u);
            if (u.release.x > 0.0) shaped.xyz += releaseThrow(p, u);
            glow = max(glow, shaped.w);
            if (sparkled > 0.0) {
                shaped.xyz += hatJolt(identity, u);
                glow = max(glow, u.hat.z);
            }
            return shaped.xyz;
        }

        """
}
