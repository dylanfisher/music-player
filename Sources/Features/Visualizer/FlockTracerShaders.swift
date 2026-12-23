import Choreography

/// Trails on a few particles only (ADR 0434, `Tracers`), in Metal: `u.tracers` x the share of
/// the flock that are tracers, by a hash of each particle's own number, 1 for every particle
/// as before; y the frames of motion the rest's streaks span at most; z how many times longer
/// a tracer's streak is than the directed length; w how many times its light a tracer's line
/// carries. At a share of 1 a streak is drawn as before, bit for bit.
enum FlockTracerShaders {
    static let source = """
        // Whether the particle numbered `number` is a tracer: its place in the tracers' order,
        // 0 up to 1, under the share, so a larger share holds every particle a smaller did.
        static bool isTracer(float number, constant FlockUniforms &u) {
            return random01(as_type<uint>(number) ^ \(Tracers.salt)u) < u.tracers.x;
        }

        // What a particle's streak's frames are multiplied by, and its line's light: a
        // tracer's streak is the directed one, the tracer palette's lengthening (ADR 0248) on
        // it, times `u.tracers.z`, its light `u.tracers.w` times its own; the rest's streak
        // spans no more than `u.tracers.y` frames, so a fast particle draws sharp, and less
        // near the eye, `depth` its distance (clip w), so a near one still draws as a point.
        struct StreakScale {
            float frames;
            float light;
        };

        static StreakScale streakScale(half3 light, float number, float depth,
                                       constant FlockUniforms &u) {
            StreakScale out;
            out.frames = tracerLonger(light, number, u);
            out.light = 1.0;
            if (u.tracers.x >= 1.0) return out;
            if (isTracer(number, u)) {
                out.frames *= u.tracers.z;
                out.light = u.tracers.w;
            } else {
                float near = saturate(depth * \(1 / Tracers.sharpFrom));
                out.frames = min(1.0, u.tracers.y / max(u.look.y, 1e-6)) * near * near;
            }
            return out;
        }

        // A tracer's light `light` in a tracer showing (ADR 0500): toward the showing's tint by
        // `u.lines.z`, at its own brightest channel, the hue `u.lines.w` or white below 0. With
        // no tint, the light as it is.
        static half3 tracerTint(half3 light, float number, constant FlockUniforms &u) {
            if (u.lines.z <= 0.0 || u.tracers.x >= 1.0 || !isTracer(number, u)) return light;
            float3 rgb = float3(light);
            float brightest = max(rgb.r, max(rgb.g, rgb.b));
            float3 tint = u.lines.w < 0.0 ? float3(1.0) : hueColor(u.lines.w, 1.0);
            return half3(mix(rgb, tint * brightest, u.lines.z));
        }

        """
}

extension FlockTracerShaders {
    /// The uniform at a tracers' `share`, a tracer showing's (ADR 0500) lengthening and light
    /// on it; at 1, (1, 0, 1, 1), which draws every streak as before.
    static func uniform(
        share: Float, showing: TracerShowing.Frame = TracerShowing.Frame()
    ) -> SIMD4<Float> {
        share >= 1
            ? SIMD4(1, 0, 1, 1)
            : SIMD4(
                share, Tracers.sharpFrames, Tracers.longer * showing.longer,
                Tracers.light * showing.light)
    }

    /// The tracer showing's tint for `lines.zw` (`tracerTint`): its share and its hue, -1 for
    /// white; (0, 0) for none, which draws every tracer in its own color.
    static func tint(_ showing: TracerShowing.Frame) -> SIMD2<Float> {
        showing.tint > 0 ? SIMD2(showing.tint, showing.hue) : .zero
    }

    /// The share of the flock the slow trails (ADR 0248) are drawn for: the ambience's, no
    /// more than the tracers', so on fast music a trail that comes in is a few lines and not
    /// a veil over the body.
    static func slowTrailShare(_ share: Float, tracers: Float) -> Float { min(share, tracers) }
}
