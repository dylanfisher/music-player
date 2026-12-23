import Choreography

/// Swimmers in music in Metal (ADR 0497, `SwimmerMusic`), read from `FlockUniforms.swimMusic`:
/// forces in the swimmers' kernel (rule 17), behind a branch on the lanes, so at 0 the step is
/// ADR 0464's to the bit.
///
/// The body's flow and circulation, by x, the lever times the look's strength: the body's flow
/// field in place of the swimmers' slow one; a pull toward the mean velocity a fifth of the
/// radius round the swimmer, by how much of the body is there, so a swimmer beside a turning
/// part turns with it; and the orbs' spin round their axes, whole. Each lifts the swimmer's top
/// by the speed it asks for past it, only where the body is, so the cells out in the open keep
/// their slow pace.
///
/// The drums' pushes, by y, the lever: the kick's waves and thump, the breath, the shocks, the
/// drop's release, the snare's throw and the hat's jolt, as the body gets them, and the kick's
/// throw as a burst along the swimmer's own heading. Each swimmer takes them by a number of its
/// own, so no hit moves the swimmers as one sheet, and by the edge patches' share where it
/// sits (ADR 0491). The shares Swimmers feel the body already gives (ADR 0440) are taken off,
/// so both together give the body's whole push. While escape strands are out (ADR 0493), a
/// swimmer the field lets go is pushed out along it, as the body's particles are.
enum SwimmerMusicShaders {
    /// How fast a swimmer takes on the mean velocity round it where the body is as dense as it
    /// settles, a second.
    static let carry: Float = 4
    /// The density, over the body's settling density, at which a place counts as the body's
    /// whole for the carry and the top's lift.
    static let near: Float = 0.5
    /// The seconds of the orbs' spin a swimmer's top is lifted by.
    static let spinSeconds: Float = 0.5
    /// The least and most share of the drums' pushes a swimmer takes, by its own number.
    static let ownLeast: Float = 0.3
    static let ownMost: Float = 1.7
    /// The share of the kick's throw a swimmer takes as a burst along its own heading.
    static let burst: Float = 0.6
    /// The salt of each swimmer's own number.
    static let salt: UInt32 = 0x0497_D2C5

    static let source = """
        static float edgePatchOf(float3 from, float r, constant FlockUniforms &u);

        // What Swimmers in music does to the swimmer `identity` at `p` moving at `v` whose top
        // is `top`: `a` the acceleration, `lift` the speed added to its top, `hit` its light.
        // Called only while `u.swimMusic` is over 0.
        struct SwimMusic {
            float3 a;
            float lift;
            float hit;
        };

        static SwimMusic swimMusicOf(float3 p, float3 v, uint identity, float top,
                                     constant FlockUniforms &u, constant Orb *orbs,
                                     constant Shock *shocks,
                                     texture3d<float, access::sample> atlas) {
            SwimMusic music = {float3(0.0), 0.0, 0.0};
            float m = u.swimMusic.x;
            if (m > 0.0) {
                // The body's flow in place of the swimmers' own slow flow.
                float3 flow = flowAt(p, u.motion.w, u.flock.y) * u.bounds.w;
                float3 own = flowAt(p, u.motion.w, u.swimFlock.z) * u.swimFlock.w;
                music.a += m * u.steer.w * (flow - own);
                // The body's circulation round the swimmer: its mean velocity a reach away on
                // six sides, past the swimmer's own cell, by how much of the body is there.
                float d = \(SwimmerJoin.reach) * u.reach.x;
                float4 around = (densityAt(p + float3(d, 0.0, 0.0), atlas, u)
                                 + densityAt(p - float3(d, 0.0, 0.0), atlas, u)
                                 + densityAt(p + float3(0.0, d, 0.0), atlas, u)
                                 + densityAt(p - float3(0.0, d, 0.0), atlas, u)
                                 + densityAt(p + float3(0.0, 0.0, d), atlas, u)
                                 + densityAt(p - float3(0.0, 0.0, d), atlas, u)) / 6.0;
                float body = saturate(around.a / max(\(near) * u.steer.z, 1e-4));
                float3 mean = around.rgb / max(around.a, 1e-4);
                music.a += m * \(carry) * body * (mean - v);
                // The orbs' spin round their axes, the part of their force across the way out.
                float3 spun = 0.0;
                for (uint orb = 0; orb < uint(u.orbShape.z); orb++) {
                    float3 offset = p - orbs[orb].center.xyz;
                    float3 across = cross(orbs[orb].axis.xyz, offset / max(length(offset), 1e-6));
                    spun += dot(orbAcceleration(p, orbs[orb], u), across)
                        / max(dot(across, across), 1e-6) * across;
                }
                music.a += m * spun;
                float asked = max(max(length(mean), length(flow)) - top, 0.0);
                music.lift += m * (body * asked + \(spinSeconds) * length(spun));
            }
            float drums = u.swimMusic.y;
            if (drums > 0.0) {
                float own = \(ownLeast) + \(ownMost - ownLeast)
                    * random01((identity * 0x2C1B3C6Du) ^ \(salt)u);
                float edge = edgePatchOf(p - u.thrown.xyz, length(p - u.thrown.xyz), u);
                // What Swimmers feel the body gives already, taken off (`SwimmerFeel`).
                float rest = 1.0 - \(SwimmerFeel.kick) * u.swimFeel.x;
                float4 waved = wavePush(p, u);
                float3 pushed = waved.xyz + u.kick.y * p + u.breath.x * p;
                float lift = u.kick.w * waved.w + abs(u.kick.z) * length(p);
                float shocked = 0.0;
                pushed += rest * shockPush(p, identity, shocks, shocked);
                if (u.release.x > 0.0) {
                    float4 released = releaseThrow(p, identity, u);
                    pushed += rest * released.xyz;
                    lift += rest * released.w;
                }
                float2 place = hitPlaceOf(p, u);
                if (u.swimFeel.w == 0.0) {
                    float snared = 1.0 - \(SwimmerFeel.snare) * u.swimFeel.x;
                    float4 swept = snareThrow(p, identity, place, u);
                    pushed += snared * swept.xyz;
                    lift += snared * u.snare.w * swept.w;
                }
                if (hatShare(identity, place.y, u) > 0.0) {
                    pushed += hatJolt(identity, u);
                    lift += u.hat.w;
                }
                // The kick's throw as a burst along the swimmer's own heading.
                float speed = length(v);
                float3 heading = speed > 1e-6 ? v / speed : float3(0.0);
                pushed += rest * \(burst) * u.kickThrow.x * heading;
                lift += rest * \(burst) * u.kickThrow.y;
                music.a += drums * own * edge * pushed;
                music.lift += drums * own * edge * lift;
                music.hit = drums * max(waveGlow(p, u), shocked);
            }
            return music;
        }

        """
}
