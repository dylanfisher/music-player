import Choreography

/// Swimmers that belong to the forms (ADR 0464): the owner, 2026-12-20, at Anaximander's Time
/// Stick 0:38, "more obvious the little swimmer cells were a part of the circular structures
/// (they get pulled in, etc)", where the swimmers lay over the rings and the dark centre alike.
/// All times the panel's Swimmers Join, directed (`FlockUniforms.swimJoin.x`), and none at 0,
/// so the swimmers' step is ADR 0440's.
///
/// A swimmer reads the density grid the swimmers' step already reads, six samples a fifth of
/// the radius round it, past its own cell, since the grid can't tell the body's particles from
/// the swimmers' and the swimmers' small cells may be denser than the body. It is drawn up
/// that wider slope toward the body's dense parts (a ring's band, a strand), less as the
/// density round it comes up to the density the body settles at; there it gives up most of
/// the separation that pushed it off the body and takes on the mean velocity round it, so a
/// ring's own motion or the kick's pass through it carries the swimmer along. Where the slope
/// is clear it stands in for ADR 0440's pull toward the bound's centre, which filled the
/// form's dark hollow.
enum SwimmerJoin {
    /// How hard a swimmer is drawn up the slope, a share of the body's top speed a second.
    static let pull: Float = 12
    /// The share of the swimmers' separation given up in a cell as dense as the body settles.
    static let give: Float = 0.9
    /// How fast a swimmer takes on the mean velocity around it where that dense, a second.
    static let carry: Float = 3
    /// How far around a swimmer the body is read, in the bound's radii: past a swimmer's
    /// own cell (`SwimmerShaders.shootPlace`), so the swimmers' cells don't read as the body.
    static let reach: Float = 0.2
    /// The density, over the body's settling density, at which a place counts as the body's
    /// whole: a formed body stands at about three times it (ADR 0440).
    static let dense: Float = 3

    static let source = """
        // What Swimmers Join does to swimmer at `p` moving at `v`: `a` the acceleration,
        // `give` the share of its separation given up, `top` the speed added to its top so a
        // fast part of the body can carry it. Called only while `u.swimJoin.x` is over 0.
        struct SwimJoined {
            float3 a;
            float give;
            float top;
        };

        static SwimJoined swimJoined(float3 p, float3 v, constant FlockUniforms &u,
                                     texture3d<float, access::sample> atlas) {
            float j = u.swimJoin.x;
            // The density and momentum a cell's width or two around, six samples a reach
            // apart: the body is large and the swimmers' own cells small, so this reads the
            // body where the swimmer's own cell alone would read the swimmers.
            float d = \(reach) * u.reach.x;
            float4 xs = densityAt(p + float3(d, 0.0, 0.0), atlas, u);
            float4 xn = densityAt(p - float3(d, 0.0, 0.0), atlas, u);
            float4 ys = densityAt(p + float3(0.0, d, 0.0), atlas, u);
            float4 yn = densityAt(p - float3(0.0, d, 0.0), atlas, u);
            float4 zs = densityAt(p + float3(0.0, 0.0, d), atlas, u);
            float4 zn = densityAt(p - float3(0.0, 0.0, d), atlas, u);
            float4 around = (xs + xn + ys + yn + zs + zn) / 6.0;
            float3 slope = float3(xs.a - xn.a, ys.a - yn.a, zs.a - zn.a) / (2.0 * d);
            // How far the place is the body's: 1 at `dense` times the density it settles at.
            float body = saturate(around.a / max(\(dense) * u.steer.z, 1e-4));
            // The slope read against one across the bound's whole radius, so a clear slope
            // pulls nearly whole and the flat empty space barely.
            float steep = length(slope);
            float seen = steep / (steep + u.steer.z / max(u.reach.x, 1e-4));
            float3 up = steep > 1e-6 ? slope / steep : float3(0.0);
            SwimJoined joined;
            joined.a = j * \(pull) * u.motion.y * (1.0 - body) * seen * up;
            // ADR 0440's pull toward the bound's centre gives way where the slope is clear.
            if (u.swimFeel.x > 0.0) {
                float3 from = u.thrown.xyz - p;
                joined.a -= j * seen * u.swimFeel.x * \(SwimmerFeel.gather) * u.motion.y * from
                    / max(length(from), \(SwimmerFeel.gatherNear));
            }
            float3 mean = around.rgb / max(around.a, 1e-4);
            joined.a += j * \(carry) * body * (mean - v);
            joined.give = j * \(give) * body;
            joined.top = j * body
                * max(length(mean) - \(SwimmerShaders.topShare) * u.softSpeed.z, 0.0);
            return joined;
        }

        """
}
