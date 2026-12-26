import Choreography
import simd

/// What the music does to the particles outside the body: a soft turn, tint and gathering for the
/// part they follow (`BackgroundPart`, ADR 0602), and for the kicks that lead it (`BackgroundAnswers`,
/// ADR 0601): a push outward in the world's own kernel and in the strike between its turns, a
/// harder draw back to their places, and in the draws their light and a streak
/// from where each was at the kick. Those outside are picked by the numbers that let them out
/// (`LargerWorldGrid.membership`); the draws, which have no identity, tell them by their place.
enum BackgroundAnswerShaders {
    /// The density of the outer cells, in the unit of `LargerWorldGrid.evenOver`, half of whose light
    /// a mass's streaks give up.
    static let thick: Float = 1.5
    /// What a burst keeps of its push on those the flocks out there hold.
    static let heldShare: Float = 0.12

    /// Puts `world`'s answers in the uniforms: `roam`'s first x the push, y the draw back, z the kick's
    /// number and w how many times their own light those outside have, 0 for no answer; the second
    /// x the seconds of the streaks, y their pixels' light and z how far a kick leads.
    /// Of `world`'s part, the third is the way it turns round and crosses by with the turn, and the
    /// fourth the hue's front, how much it colors, the hue and the gathering.
    static func encode(_ u: inout FlockUniforms, _ world: LargerWorld.Frame) {
        let answers = world.answers
        u.roam.1.z = answers.lead
        let part = world.part
        if !part.isNone {
            u.roam.2 = SIMD4(part.axis, part.turn)
            u.roam.3 = SIMD4(part.front, part.tint, part.hue, part.gather)
        }
        guard !answers.isNone else { return }
        u.roam.0 = SIMD4(answers.burst, answers.back, answers.number, 1 + answers.flash)
        u.roam.1 = SIMD4(answers.trail, answers.trailLight, answers.lead, 0)
    }

    static let source = """
        // The density a particle outside keeps, over the settling one: its color's heat, under which
        // it carries, while a kick leads, how thick the outer cells are there, for `roamDrawn`.
        static float roamCrowd(bool called, float density, constant FlockUniforms &u) {
            float own = called ? 1.1 : 0.6;
            if (u.roam[1].z == 0.0) return own;
            return own - (called ? 0.1 : 0.5) * density / (density + \(thick));
        }
        // The push outward of a kick that leads the music on particle `identity` at `p`: on some of
        // those outside, more of them on some sides, each at its own strength and somewhat its own
        // way, so no shell goes out. Those called out are the flocks' (ADR 0603), which have throws
        // of their own: the likelier flocks are, the less it does to them, here and in the strike
        // between the turns, or no flock stays whole.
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
            float left = worldCalled(identity, u)
                ? mix(1.0, \(heldShare), smoothstep(1.0, 1.5, u.world.w)) : 1.0;
            return left * u.roam[0].x * (0.2 + 1.3 * own * own) * (0.4 + 0.6 * side)
                * smoothstep(0.6, 1.0, r) * normalize(way + 0.8 * uneven);
        }
        // What those outside at `q` do for the part of the music they follow: they turn, one stream
        // more than the next, and gather where they thicken or let go. Slow ones are led on a
        // little, or a turn wouldn't show.
        static float3 roamPart(float3 q, float3 v, float3 slope, float density, float one,
                               constant FlockUniforms &u) {
            if (u.roam[2].w == 0.0 && u.roam[3].w == 0.0) return 0.0;
            float3 uneven = organicWave3(0.7 * q, 0.1 * u.motion.w);
            float3 axis = normalize(u.roam[2].xyz + 0.6 * uneven);
            float turn = u.roam[2].w * (0.5 + one) * (0.7 + 0.5 * uneven.y);
            return turn * (cross(axis, v) + 0.25 * cross(axis, normalize(q)))
                + 1.5 * u.roam[3].w * slope / (density + 0.5);
        }
        // The light of those outside, tinted as far as the hue's front has come across them. A clear
        // color, no brighter to the eye than the light it takes the place of, nor in its brightest
        // channel: a paler or a brighter one added up to white where hard music's lines cross.
        static float3 roamTinted(float3 light, float3 q, constant FlockUniforms &u) {
            if (u.roam[3].y == 0.0) return light;
            float edge = \(LargerWorldGrid.border) * u.grid.z;
            float out = smoothstep(0.92 * edge, 1.04 * edge, length(q));
            if (out <= 0.0) return light;
            float at = dot(q, u.roam[2].xyz) / 3.5 + 0.3 * organicWave3(0.8 * q, 0.0).x;
            float past = u.roam[3].x - at;
            float share = out * u.roam[3].y * smoothstep(-0.15, 0.1, past)
                * (0.3 + 0.7 * exp(-1.6 * max(past, 0.0)));
            // None in a monochrome palette, as with the pigments.
            uint from = uint(u.palette.x);
            uint to = uint(u.palette.y);
            share *= mix(from == 1u || from == 6u ? 0.0 : 1.0, to == 1u || to == 6u ? 0.0 : 1.0,
                         u.palette.z);
            float3 color = hueColor(u.roam[3].z, 1.0);
            float3 eye = float3(0.2289746, 0.6917385, 0.0792869);
            color *= min(dot(light, eye) / max(dot(color, eye), 1e-4),
                         max(light.r, max(light.g, light.b)));
            return mix(light, color, share);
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
