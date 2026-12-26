import Choreography

/// The escaping strands in Metal (ADR 0490, ADR 0493, `EscapeStrands`), read from
/// `FlockUniforms.strands`: a force in the steer pass (rule 17). An escape field over the ways
/// out of the body, the snare's two-octave value noise (`SnarePartMask`) sampled on the unit way
/// at the drawn scale and drifting, leans toward the drawn side by a raised threshold away from
/// it. A particle out past `edge` of the body's reach, on any look, whose way's field stands
/// over its own threshold, the drawn one raised by a jitter of its own number, is let go: the
/// field's weight gives back that share of the bound's spring and the grid's brake, it skips
/// the bound's band, the outline's pass (`BoundOutlineShaders`) and the grid's guard, and it is pushed out. How far
/// over the threshold the field stands sets the push and how far past the edge it carries, up
/// to the drawn reach at the highest peak, so each peak is a strand of its own length, thinning
/// toward its tip, and as many as the field has. Past that end the push fades and a soft spring
/// holds it; a particle the field has moved on from, still out past `stray` of the reach, is
/// kept off the band and the guard and that spring brings it back. The flock's own steering and
/// a sideways push that turns with a second noise bend each strand as it goes. With the weight
/// 0 the steer pass skips all of it, and the flock moves as before, bit for bit.
enum EscapeStrandShaders {
    /// How far out a particle must be, as a share of the body's reach, to be let go: half way,
    /// so a cell or other compact form inside the reach has strands too. Past `stray` a
    /// particle the field has left stays free until the spring brings it back.
    static let edge: Float = 0.5
    static let stray: Float = 1.3
    /// How much the threshold rises on the far side from the drawn side, and at most by a
    /// particle's own number, in the noise's units.
    static let lean: Float = 0.2
    static let jitter: Float = 0.06
    /// The push out at the highest peak, in body reaches a second squared, and its least share
    /// at a peak's foot; the sideways push's share of it.
    static let push: Float = 12
    static let footPush: Float = 0.3
    static let bend: Float = 0.8
    /// The share of the headroom from the threshold to the noise's top over which a peak
    /// carries its whole reach: the noise seldom comes near its top.
    static let peak: Float = 0.4
    /// The spring back past a strand's end, 1/s², and how much outward speed is lost a second
    /// over the push's fade.
    static let back: Float = 1.5
    static let damping: Float = 1.5

    /// Whether the field lets a particle go, before the bound's code, which reads it. The noise
    /// is `SnarePartMask`'s, defined later in the source.
    static let membership = """
        static float partNoise(float3 x, uint seed);

        // Whether the escape field is out.
        static bool strandsOut(constant FlockUniforms &u) {
            return steerBuilds && u.strands[0].x > 0.0;
        }

        // How far over its own threshold the escape field stands for the particle numbered
        // `number` on the unit way `way`, below 0 where it doesn't.
        static float strandOver(float3 way, float number, constant FlockUniforms &u) {
            float4 field = u.strands[0];
            float4 side = u.strands[1];
            float4 drift = u.strands[2];
            float n = partNoise(way * field.w + drift.xyz, uint(drift.w));
            float facing = 0.5 - 0.5 * dot(way, side.xyz);
            return n - field.y - \(lean) * facing - \(jitter) * fract(number * 6151.0);
        }

        // The escape field's step of the particle numbered `number`, `from` the bound's centre
        // at `r`: x how far over its threshold the field stands, y 1 where it lets it go. Worked
        // out once a step, since the noise takes 16 hashes; 0 with the field in.
        static float2 strandAt(float3 from, float r, float number, constant FlockUniforms &u) {
            if (!strandsOut(u) || r <= \(edge) * u.reach.x) return 0.0;
            float over = strandOver(from / r, number, u);
            return float2(over, r > \(stray) * u.reach.x || over > 0.0 ? 1.0 : 0.0);
        }

        // Whether it lets the particle go, for the passes after the steer, which only ask: the
        // noise's second octave, a third of it and 0 to 1, is read only where it can still decide.
        static float partOctave(float3 x, uint seed);
        static bool strandFrees(float3 from, float number, constant FlockUniforms &u) {
            if (!strandsOut(u)) return false;
            float r = length(from);
            if (r <= \(edge) * u.reach.x) return false;
            if (r > \(stray) * u.reach.x) return true;
            float4 drift = u.strands[2];
            float3 way = from / r;
            float3 x = way * u.strands[0].w + drift.xyz;
            float facing = 0.5 - 0.5 * dot(way, u.strands[1].xyz);
            float least = 3.0 * (u.strands[0].y + \(lean) * facing
                                 + \(jitter) * fract(number * 6151.0));
            float low = 2.0 * partOctave(x, uint(drift.w));
            if (low + 1.0 <= least) return false;
            if (low > least) return true;
            return low + partOctave(2.03 * x + 17.0, uint(drift.w) + 1u) > least;
        }

        """

    static let source = """
        // The escape field's acceleration of the particle numbered `number` at `p`, moving at
        // `v`, `from` the bound's centre at `r` with its wall at `wall`, let go by a field `over`
        // its threshold there. The push out as far as the field stands over its threshold, fading to a
        // soft spring past the strand's end, a sideways push by a second noise, and the share of
        // the bound's spring and the grid's brake the field's weight gives back.
        static float3 strandPull(float3 p, float3 v, float3 from, float r, float wall, float dt,
                                 float over, constant FlockUniforms &u) {
            float4 field = u.strands[0];
            float4 side = u.strands[1];
            float4 drift = u.strands[2];
            float3 way = from / max(r, 1e-4);
            float height = saturate(over / max(\(peak) * field.z, 1e-4));
            float end = u.reach.x * (1.0 + side.w * height);
            float fade = 1.0 - smoothstep(0.75 * end, end, r);
            float strength = height > 0.0 ? \(footPush) + \(1 - footPush) * height : 0.0;
            float3 across = cross(side.xyz, way);
            float turn = partNoise(way * 0.5 * field.w + 0.7 * drift.xyz, uint(drift.w) + 3u);
            float3 pushed = \(push) * u.reach.x * strength * fade
                * (way + \(bend) * (2.0 * turn - 1.0) * across);
            float outward = max(dot(v, way), 0.0);
            float3 held = (\(back) * max(r - end, 0.0) + \(damping) * (1.0 - fade) * outward)
                * way;
            float3 walled = boundSpring(from, r, wall, u.body.x, u);
            if (u.selfHold.x > 0.0) walled *= 1.0 - u.selfHold.x;
            float3 given = walled + gridEdgeBrake(p, v, dt, u);
            return field.x * (pushed - held + given);
        }

        """
}

extension FlockRenderer {
    /// The escape field from `direction`, none with the director off: x the weight, y the
    /// noise's threshold for the drawn share (`SnarePartMask.pieceThreshold`), z the headroom
    /// from it to the noise's top, w the scale; the side and the reach in body radii; the
    /// drift and the seed. The director has applied Escape Strands.
    static func encodeStrands(_ uniforms: inout FlockUniforms, _ direction: Direction?) {
        uniforms.strands = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
        guard let frame = direction?.escapeStrands, frame.weight > 0 else { return }
        let threshold = SnarePartMask.pieceThreshold(frame.share)
        let top = SnarePartMask.pieceLevels[SnarePartMask.pieceLevels.count - 1]
        uniforms.strands.0 = SIMD4(frame.weight, threshold, top - threshold, frame.scale)
        uniforms.strands.1 = SIMD4(frame.side, frame.reach)
        uniforms.strands.2 = SIMD4(frame.drift, frame.seed)
    }
}
