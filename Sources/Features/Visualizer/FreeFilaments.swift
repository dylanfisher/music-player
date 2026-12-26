import Choreography

/// Filaments in the free looks at high counts (ADR 0425). A free look (the field, the shells,
/// the ribbons) has no shape or formation to pull its flock into a strand, so past
/// `FlockRenderer.grainCount` particles its body is felt that fine structure has nothing to
/// thin. A slowly drifting noise field draws each particle toward the nearest place where the
/// field is zero, so the flock gathers into thin curved sheets, seen edge on as bright threads,
/// with dark between, which the look's own motion carries and bends. The field turns as the music
/// moves it, and the flow and the hits tear the sheets, so no web of them stands (ADR 0520). A
/// force only, by the lever, the count's reach past `grainCount` and the share of the look no
/// shape, formation, cells look or vortex holds: the vortex's spin carves its own ring, which the
/// sheets filled.
enum FreeFilaments {
    /// The field's features a unit of the flock's space: about 2.5 sheets across its radius.
    static let scale: Float = 2.5
    /// The width the pull reaches across, in the field's units, and its spring and damping.
    static let capture: Float = 0.05
    static let spring: Float = 32
    static let damping: Float = 12
    /// How squarely a sheet lies across the flow, as the cosine, from where the flow starts to
    /// tear it to where nothing holds it.
    static let torn: ClosedRange<Float> = 0.45...0.85
    /// How fast the tearing comes in as the field starts to turn: whole after a tenth of a turn.
    static let tearing: Float = 10

    /// The uniform's z, the pull: 0 at `grainCount` or fewer particles, at 0, or on a look
    /// all shape, exactly.
    static func uniform(count: Float, lever: Float, free: Float) -> Float {
        let reach = 1 - min(1, FlockRenderer.grainCount / count).squareRoot()
        return lever * reach * min(max(free, 0), 1)
    }

    /// The noise and the pull, which the steer pass calls behind `u.fine.z`.
    static let source = """
        // The filaments' field (ADR 0425): gradient noise with its derivative, the gradient in
        // xyz and the value in w. Corners a to h as x, y and z take 0 or 1 in that order.
        constant float filamentScale = \(scale);
        constant float filamentCapture = \(capture);
        constant float filamentSpring = \(spring);
        constant float filamentDamping = \(damping);
        constant float2 filamentTorn = float2(\(torn.lowerBound), \(torn.upperBound));
        constant float filamentTearing = \(tearing);

        static float3 filamentCorner(int3 corner) {
            uint h = hash(uint(corner.x) * 73856093u ^ uint(corner.y) * 19349663u
                          ^ uint(corner.z) * 83492791u) % 12u;
            float a = (h & 1u) ? -1.0 : 1.0;
            float b = (h & 2u) ? -1.0 : 1.0;
            return h < 4u ? float3(a, b, 0.0) : h < 8u ? float3(a, 0.0, b) : float3(0.0, a, b);
        }

        // The corner's gradient turned `turn` times over, times a rate of its own, so the field
        // changes everywhere, each part of it its own way, and its zeros move, part and join
        // (ADR 0520). A parabola stands in for the sine.
        static float3 filamentTurned(int3 corner, float turn) {
            // The sides multiplied are mixed enough that one round more finds no likeness between
            // neighbors, and the noise takes eight corners.
            uint drawn = uint(corner.x) * 73856093u ^ uint(corner.y) * 19349663u
                ^ uint(corner.z) * 83492791u;
            drawn = (drawn ^ (drawn >> 15u)) * 0x846ca68bu;
            float rate = 0.5 + float((drawn >> 6u) & 255u) * (1.0 / 255.0);
            float2 at = fract(turn * rate + float2(0.25, 0.0)) * 2.0 - 1.0;
            float2 swing = -4.0 * at * (1.0 - abs(at));
            // One of the twelve edges, and the axis square to it that it turns to.
            float a = (drawn & 0x4000u) != 0u ? -swing.x : swing.x;
            float b = (drawn & 0x8000u) != 0u ? -swing.x : swing.x;
            float c = 1.4142 * swing.y;
            uint plane = ((drawn >> 16u) * 3u) >> 16u;
            return plane == 0u ? float3(a, b, c) : plane == 1u ? float3(a, c, b) : float3(c, a, b);
        }

        // The field standing or, with `turns`, turned: two copies, so the standing one's code
        // and its rounding are what they were.
        template <bool turns>
        static float3 filamentGradient(int3 corner, float turn) {
            return turns ? filamentTurned(corner, turn) : filamentCorner(corner);
        }

        template <bool turns>
        static float4 filamentNoise(float3 x, float turn) {
            float3 cell = floor(x);
            int3 i = int3(cell);
            float3 f = x - cell;
            float3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
            float3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
            float3 ga = filamentGradient<turns>(i, turn);
            float3 gb = filamentGradient<turns>(i + int3(1, 0, 0), turn);
            float3 gc = filamentGradient<turns>(i + int3(0, 1, 0), turn);
            float3 gd = filamentGradient<turns>(i + int3(1, 1, 0), turn);
            float3 ge = filamentGradient<turns>(i + int3(0, 0, 1), turn);
            float3 gf = filamentGradient<turns>(i + int3(1, 0, 1), turn);
            float3 gg = filamentGradient<turns>(i + int3(0, 1, 1), turn);
            float3 gh = filamentGradient<turns>(i + int3(1, 1, 1), turn);
            float va = dot(ga, f);
            float vb = dot(gb, f - float3(1.0, 0.0, 0.0));
            float vc = dot(gc, f - float3(0.0, 1.0, 0.0));
            float vd = dot(gd, f - float3(1.0, 1.0, 0.0));
            float ve = dot(ge, f - float3(0.0, 0.0, 1.0));
            float vf = dot(gf, f - float3(1.0, 0.0, 1.0));
            float vg = dot(gg, f - float3(0.0, 1.0, 1.0));
            float vh = dot(gh, f - float3(1.0, 1.0, 1.0));
            float k1 = vb - va, k2 = vc - va, k3 = ve - va;
            float k4 = va - vb - vc + vd, k5 = va - vc - ve + vg, k6 = va - vb - ve + vf;
            float k7 = -va + vb + vc - vd + ve - vf - vg + vh;
            float value = va + u.x * k1 + u.y * k2 + u.z * k3 + u.x * u.y * k4
                + u.y * u.z * k5 + u.z * u.x * k6 + u.x * u.y * u.z * k7;
            float3 gradient = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.z * (ge - ga)
                + u.x * u.y * (ga - gb - gc + gd) + u.y * u.z * (ga - gc - ge + gg)
                + u.z * u.x * (ga - gb - ge + gf)
                + u.x * u.y * u.z * (-ga + gb + gc - gd + ge - gf - gg + gh)
                + du * (float3(k1, k2, k3) + u.yzx * float3(k4, k5, k6)
                        + u.zxy * float3(k6, k4, k5) + u.yzx * u.zxy * k7);
            return float4(gradient, value);
        }

        // The pull toward a sheet `place` capture widths away, times the top speed, on a particle
        // moving across it at `speed`: the spring and its damping as they stand at the end of the
        // turn, not its start. Taken at the start, a turn of 1/20 s is too long for so stiff a
        // spring, and the particle swings through the sheet faster each time (ADR 0612).
        static float filamentPull(float strength, float place, float top, float speed, float dt) {
            float held = filamentDamping
                + filamentSpring * top * (filamentScale / filamentCapture) * dt;
            return strength * (filamentSpring * place + held * speed)
                / (1.0 + strength * held * dt);
        }

        // The pull toward the field's zero: a spring on the distance to it, the field's value
        // over its slope, that gives out a capture width away, and a damping of the speed
        // across it, so the particles settle into the sheet instead of swinging through it.
        // The field drifts slowly through the flock, so its sheets don't hold still in space.
        static float3 filamentsAt(float3 p, float3 w, constant FlockUniforms &u) {
            float t = u.motion.w * 0.03;
            float4 field = filamentNoise<false>(p * filamentScale + float3(t, 0.37 * t, 0.0), 0.0);
            float slope = length(field.xyz);
            if (slope < 1e-3) return float3(0.0);
            float3 across = field.xyz / slope;
            float x = field.w / slope / filamentCapture;
            float near = exp(-0.5 * x * x);
            float top = max(u.motion.y, 1e-3);
            float pull = filamentPull(u.fine.z * near, top * x, top, dot(w, across), u.motion.x);
            return -pull * across;
        }

        // The same pull toward the field turned `u.fine.w` times over, `u.fine.z` its strength
        // with the sign turned (ADR 0520). The `flowing` current tears the sheets that lie across
        // it and leaves those along it, so what stays is strands open at their ends, not cells;
        // and a particle lets go of its sheet while it is `struck`, by a hit or a wave.
        static float3 tornFilamentsAt(float3 p, float3 w, float3 flowing, float struck,
                                      constant FlockUniforms &u) {
            float t = u.motion.w * 0.03;
            float4 field =
                filamentNoise<true>(p * filamentScale + float3(t, 0.37 * t, 0.0), u.fine.w);
            float slope = length(field.xyz);
            if (slope < 1e-3) return float3(0.0);
            float3 across = field.xyz / slope;
            float x = field.w / slope / filamentCapture;
            float facing = abs(dot(across, flowing)) / (length(flowing) + 1e-3);
            float torn = max(smoothstep(filamentTorn.x, filamentTorn.y, facing), saturate(struck));
            float near = exp(-0.5 * x * x) * (1.0 - min(u.fine.w * filamentTearing, 1.0) * torn);
            float top = max(u.motion.y, 1e-3);
            float pull = filamentPull(-u.fine.z * near, top * x, top, dot(w, across), u.motion.x);
            return -pull * across;
        }

        """
}
