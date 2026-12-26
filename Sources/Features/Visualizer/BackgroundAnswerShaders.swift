import Choreography
import simd

/// What the kicks that lead the music do to the particles outside the body (`BackgroundAnswers`,
/// ADR 0601): a push outward in the world's own kernel and in the strike between its turns, a
/// harder draw back to their places, and in the draws their light and a streak
/// from where each was at the kick. Those outside are picked by the numbers that let them out
/// (`LargerWorldGrid.membership`); the draws, which have no identity, tell them by their place.
enum BackgroundAnswerShaders {
    /// The density of the outer cells, in the unit of `LargerWorldGrid.evenOver`, half of whose light
    /// a mass's streaks give up.
    static let thick: Float = 1.5

    /// Puts `answers` in the uniforms: `roam`'s first x the push, y the draw back, z the kick's
    /// number and w how many times their own light those outside have, 0 for no answer; the second
    /// x the seconds of the streaks and y their pixels' light.
    static func encode(_ u: inout FlockUniforms, _ answers: BackgroundAnswers.Frame) {
        u.world.w = answers.lead
        guard !answers.isNone else { return }
        u.roam.0 = SIMD4(answers.burst, answers.back, answers.number, 1 + answers.flash)
        u.roam.1 = SIMD4(answers.trail, answers.trailLight, 0, 0)
    }

    static let source = """
        // The density a particle outside keeps, over the settling one: its color's heat, under which
        // it carries, while a kick leads, how thick the outer cells are there, for `roamDrawn`.
        static float roamCrowd(bool called, float density, constant FlockUniforms &u) {
            float own = called ? 1.1 : 0.6;
            if (u.world.w == 0.0) return own;
            return own - (called ? 0.1 : 0.5) * density / (density + \(thick));
        }
        // The push outward of a kick that leads the music on particle `identity` at `p`: on some of
        // those outside, more of them on some sides, each at its own strength and somewhat its own
        // way, so no shell goes out.
        static float3 roamBurst(float3 p, uint identity, constant FlockUniforms &u) {
            if (u.roam[0].x == 0.0) return 0.0;
            float3 q = canvasIn(p, u);
            float r = length(q);
            float3 way = q / max(r, 1e-4);
            uint key = hash(identity ^ (uint(u.roam[0].z) * 0x9E3779B9u));
            float3 uneven = organicWave3(1.9 * way + 0.37 * u.roam[0].z, 0.0);
            float side = smoothstep(-0.5, 0.5, uneven.x);
            if (random01(key) > 0.15 + 0.75 * side) return 0.0;
            float own = random01(key + 1u);
            return u.roam[0].x * (0.2 + 1.3 * own * own) * (0.4 + 0.6 * side)
                * smoothstep(0.6, 1.0, r) * normalize(way + 0.8 * uneven);
        }

        """

    static let drawing = """
        // How a particle at `p` is drawn while a kick leads the music, by how far outside the body
        // it is: its light, the seconds of its way its streak is longer by and that streak's light,
        // less in the thick of a mass, where the streaks add up to a white one.
        static float3 roamDrawn(float3 p, float crowd, constant FlockUniforms &u) {
            if (u.roam[0].w == 0.0) return float3(1.0, 0.0, 0.0);
            float edge = \(LargerWorldGrid.border) * u.grid.z;
            float out = smoothstep(0.92 * edge, 1.04 * edge, length(canvasIn(p, u)));
            float own = crowd / u.steer.z;
            float thin = 1.0 - saturate(own > 0.8 ? 10.0 * (1.1 - own) : 2.0 * (0.6 - own));
            return float3(mix(1.0, u.roam[0].w, out * (0.25 + 0.75 * thin)), out * u.roam[1].x,
                          thin * thin * u.roam[1].y);
        }

        """
}
