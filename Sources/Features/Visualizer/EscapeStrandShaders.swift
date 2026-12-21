import Choreography

/// The escaping strands in Metal (ADR 0490, `EscapeStrands`), read from `FlockUniforms.strands`:
/// a force in the steer pass (rule 17). Each strand holds a thin share of the particles, by
/// their own number. Each is pulled toward a place of its own on a curve from just inside the
/// body's edge, through the strand's middle point, out to its far point, and a ball round that
/// place, narrowing toward the tip and swelling and thinning along the stream as it sways, so
/// the stream has an uneven edge and no line. The curve grows out with the strand's weight. The
/// weight also gives back that share of the bound's spring and the grid's brake, and while a
/// strand is out its particles skip the bound's band, the outline's pass (`BoundOutlineShaders`)
/// and the grid's guard, so they reach past the grid, where the density the camera's reach is
/// measured on counts nothing (`OccupancyCount`). As the weight eases away the bound takes them
/// back. With no strand out the steer pass skips all of it, and the flock moves as before, bit
/// for bit.
enum EscapeStrandShaders {
    /// The share of the particles each strand holds.
    static let share: Float = 0.02
    /// Where the stream leaves from, as a share of the body's reach along its way; the spring's
    /// rate toward a particle's place, 1/s²; and how much of its speed it loses a second.
    static let root: Float = 0.8
    static let pull: Float = 12
    static let damping: Float = 3

    /// Which particles a strand holds, before the bound's code, which reads it.
    static let membership = """
        // Whether any strand is out.
        static bool strandsOut(constant FlockUniforms &u) {
            return u.strands[0].w > 0.0 || u.strands[2].w > 0.0 || u.strands[4].w > 0.0;
        }

        // Which strand holds the particle numbered `number`, 0 to 2, or 3 for none.
        static uint strandOf(float number) {
            float pick = fract(number * 6151.0);
            return pick < \(3 * share) ? min(uint(pick / \(share)), 2u) : 3u;
        }

        // Whether a strand that is out holds the particle numbered `number`.
        static bool strandHolds(float number, constant FlockUniforms &u) {
            if (!strandsOut(u)) return false;
            uint strand = strandOf(number);
            return strand < 3u && u.strands[2u * strand].w > 0.0;
        }

        """

    static let source = """
        // The strands' acceleration of the particle numbered `number` at `p`, moving at `v`,
        // `from` the bound's centre at `r` with its wall at `wall`: none unless a strand that is
        // out holds it. The pull toward its place, and the share of the bound's spring and the
        // grid's brake the strand's weight gives back.
        static float3 strandPull(float3 p, float3 v, float3 from, float r, float wall, float dt,
                                 float number, constant FlockUniforms &u) {
            if (!strandHolds(number, u)) return float3(0.0);
            uint strand = strandOf(number);
            float4 tip = u.strands[2u * strand];
            float4 bend = u.strands[2u * strand + 1u];
            uint seed = uint(number * 16777216.0);
            float along = random01(seed * 41u + 1902u);
            float t = along * tip.w;
            float3 root = normalize(tip.xyz) * u.reach.x * \(root);
            float3 curve = (1.0 - t) * (1.0 - t) * root + 2.0 * t * (1.0 - t) * bend.xyz
                + t * t * tip.xyz;
            float wave = sin(11.0 * along + 0.6 * u.motion.w + 2.1 * float(strand));
            float width = bend.w * (1.0 - 0.7 * along) * (0.6 + 0.4 * wave);
            float3 own = inBall(random01(seed * 41u + 1903u), random01(seed * 41u + 1904u),
                                random01(seed * 41u + 1905u)) * width;
            float3 walled = boundSpring(from, r, wall, u.body.x, u);
            if (u.selfHold.x > 0.0) walled *= 1.0 - u.selfHold.x;
            float3 given = walled + gridEdgeBrake(p, v, dt, u);
            return tip.w * (\(pull) * (curve + own - p) - \(damping) * v + given);
        }

        """
}

extension FlockRenderer {
    /// The escaping strands from `direction`, in world units by the body's reach `reach`, none
    /// with the director off. The director has applied Escape Strands.
    static func encodeStrands(_ uniforms: inout FlockUniforms, _ direction: Direction?) {
        guard let frame = direction?.escapeStrands, frame.weight > 0 else {
            uniforms.strands = (.zero, .zero, .zero, .zero, .zero, .zero)
            return
        }
        let reach = uniforms.reach.x
        func world(_ strand: EscapeStrands.Strand) -> (SIMD4<Float>, SIMD4<Float>) {
            let tip = SIMD4(SIMD3(strand.tip.x, strand.tip.y, strand.tip.z) * reach, strand.tip.w)
            let bend = SIMD4(
                SIMD3(strand.bend.x, strand.bend.y, strand.bend.z) * reach, strand.bend.w * reach)
            return (tip, bend)
        }
        let (a, b, c) = (world(frame.strands[0]), world(frame.strands[1]), world(frame.strands[2]))
        uniforms.strands = (a.0, a.1, b.0, b.1, c.0, c.1)
    }
}
