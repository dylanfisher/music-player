import Choreography
import simd

/// Edge Patches (ADR 0491): a pass after the steer that takes back, from each particle outside
/// the patches, the share of a hit it doesn't keep: of the shocks' shells, the kick's wave and
/// thump and the kick's throw, as the steer gave them at the particle's place before its step,
/// and of the hit's lift of its top speed (rule 17: it only scales what exists). The share kept is a mask over the
/// directions from the bound's centre: `count` soft caps drawn from the director's seed, each
/// with its own strength, their edges bent by a slow warp of the direction so none reads as a
/// circle; outside them a particle keeps `floor` of the push. The caps together cover about the
/// director's share (`EdgePatches`); past its usual third the mask rises toward 1 everywhere,
/// the whole outline. The light on a hit stays whole. A pass of its own, so the steer kernel is
/// the one it was: scaling the pushes inside it, even by exactly 1, moved its rounding (ADR
/// 0378). With Edge Patches 0, or the director off, every lane is 0 and the pass doesn't run.
enum EdgePatchShaders {
    /// How many caps a hit's mask has.
    static let count = 4
    /// The strengths a cap is drawn from, so the patches answer at varied degrees.
    static let strengths: ClosedRange<Float> = 0.3...1
    /// The share of the push a particle outside every cap keeps.
    static let floor: Float = 0.1
    /// How far, in the cosine of the angle from a cap's centre, its edge fades either way.
    static let soft: Float = 0.12
    /// How far the warp bends a direction, and how many times round the sphere it turns.
    static let warp: Float = 0.35
    static let warpScale: Float = 2.7

    /// `FlockUniforms.edgePatch` and `edgePatchWays` for Edge Patches `lever` and the
    /// director's `share` and `seed`: x the lever, y the cosine of each cap's edge, z the
    /// mask's least, the whole outline's share past the usual third, w the warp's phase; each
    /// way a cap's centre, xyz, and its strength, w. All 0, which runs nothing, at the lever's 0
    /// or with no share.
    static func uniforms(
        lever: Float, share: Float, seed: UInt32
    ) -> (SIMD4<Float>, (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)) {
        guard lever > 0, share > 0 else { return (.zero, (.zero, .zero, .zero, .zero)) }
        var random = SeededRandom(seed: seed)
        func way() -> SIMD4<Float> {
            let z = 2 * random.next() - 1
            let turn = 2 * Float.pi * random.next()
            let ring = (1 - z * z).squareRoot()
            let strength =
                strengths.lowerBound
                + (strengths.upperBound - strengths.lowerBound) * random.next()
            return SIMD4(ring * cos(turn), ring * sin(turn), z, strength)
        }
        let ways = (way(), way(), way(), way())
        // A cap of half-angle θ covers (1 − cos θ) / 2 of the sphere.
        let each = min(share / Float(count), 0.5)
        let whole = min(max((share - EdgePatches.share) / (1 - EdgePatches.share), 0), 1)
        return (SIMD4(lever, 1 - 2 * each, whole, 2 * Float.pi * random.next()), ways)
    }

    /// Whether the pass runs for the uniforms `u`.
    static func runs(_ u: FlockUniforms) -> Bool { u.edgePatch.x > 0 }

    static let source = """
        constant float edgePatchFloor = \(floor);
        constant float edgePatchSoft = \(soft);
        constant float edgePatchWarp = \(warp);
        constant float edgePatchWarpScale = \(warpScale);

        // The share of a hit's push a particle `from` the bound's centre, `r` from it, keeps
        // under Edge Patches (ADR 0491): the most of the caps it lies in, each by its strength,
        // and `edgePatchFloor` outside them. 1 at the lever's 0, read before anything else.
        static float edgePatchOf(float3 from, float r, constant FlockUniforms &u) {
            float lever = u.edgePatch.x;
            if (lever <= 0.0) return 1.0;
            float3 way = from / max(r, 1e-4);
            way = normalize(way + edgePatchWarp
                            * sin(edgePatchWarpScale * way.yzx + u.edgePatch.w) + 1e-4);
            float lit = u.edgePatch.z;
            for (uint index = 0; index < \(count)u; index++) {
                float4 cap = u.edgePatchWays[index];
                float inside = smoothstep(u.edgePatch.y - edgePatchSoft,
                                          u.edgePatch.y + edgePatchSoft, dot(way, cap.xyz));
                lit = max(lit, cap.w * inside);
            }
            return mix(1.0, edgePatchFloor + (1.0 - edgePatchFloor) * lit, lever);
        }

        // From a particle but a swimmer, at `stored` with the velocity `v` and `density` after
        // the steer, the share of the hit's push it doesn't keep, a step of it, read where the
        // steer read it, at the place before its step, `was`. The bound's centre is the
        // steer's: a part's, thrown by a kick. A step taken back is never more than the
        // particle's speed, where the steer's speed limit cut the push. The top speed is the
        // steer's but for a shape's hold, a mingle and the build's rise. `struck` is the hit's
        // light on it.
        static void edgePatched(thread float3 &stored, thread float3 &v, float density,
                                float4 was, float struck, uint identity,
                                constant FlockUniforms &u, constant Shock *shocks,
                                texture3d<float, access::sample> hitFront) {
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            float3 p = was.xyz;
            float3 from = p - u.thrown.xyz;
            if (u.parts[0].w > 0.0) {
                uint part = min(uint(fract(was.w * 3571.0) * u.parts[1].w), 2u);
                from = p - u.parts[part].xyz;
            }
            float r = length(from);
            if (u.thrown.w < 1.0) thrownBound(u.thrown, from, r);
            float kept = edgePatchOf(from, r, u);
            float left = 1.0 - kept;
            if (left <= 0.0) return;
            float hit = 0.0;
            float glow = 0.0;
            bool travels = u.kickTravel.x > 0.0;
            float4 kicked = travels ? travelledWaves(p, hitFront, u, glow) : wavePush(p, u);
            float4 thrown = travels
                ? kickTravelled(p, identity, gridAt(p, hitFront, u).xy, u, glow)
                : kickThrow(p, identity, u);
            float3 push = shockPush(p, identity, shocks, hit) + kicked.xyz + u.kick.y * p
                + thrown.xyz;
            float3 change = -left * push * dt;
            float most = length(v);
            float size = length(change);
            if (size > most) change *= most / size;
            v += change;
            // The hit's lift of the top speed, kept by the same share: `u.hits.y` times how
            // hard it struck, and the kick's and its throw's added speed. A particle past the
            // top it keeps is slowed to it; one under it is left.
            float lift = u.hits.y * struck;
            float added = u.kick.w * (kicked.w + abs(u.kick.z) * length(p)) + thrown.w;
            if (lift > 0.0 || added > 0.0) {
                float factor = densityDragOf(density, u);
                if (u.macroAt.y > 0.0) {
                    float phase = fract(was.w * 1973.0) * 6.2831853 + u.motion.w * 0.18;
                    float trait = sin(phase) * 0.65 + sin(phase * 1.73 + was.w * 37.0) * 0.35;
                    factor *= exp2(u.macroAt.y * trait);
                }
                float2 place = hitPlaceOf(p, u);
                float given = accentGiven(struck * kept, u);
                factor = givenBack(factor, u.densityDrag.y * given);
                float top = u.motion.y * factor * (1.0 + lift * kept) + added * kept
                    + u.snare.w * snareThrow(p, identity, place, u).w
                    + (hatShare(identity, place.y, u) > 0.0 ? u.hat.w : 0.0)
                    + length(p * u.breath.y);
                // Under the soft limits a fast share runs past it, as in the steer.
                float lifted = (1.0 + lift * kept) * u.softSpeed.w;
                float pace = givenBack(u.softSpeed.y, u.densityDrag.z * given);
                if (u.limits.y > 0.5) top *= softCeiling(was.w, lifted, pace, u);
                float speed = length(v);
                if (speed > top) v *= top / speed;
            }
            stored += change * dt;
        }

        \(kernel(outlines: false))
        \(kernel(outlines: true))

        """

    /// The kernel's name, with the bound's outline after the patches or without.
    static func name(outlines: Bool) -> String {
        outlines ? "edgeOutlineParticles" : "edgePatchParticles"
    }

    /// The pass as a kernel, with `outlines` the bound's outline (`BoundOutlineShaders`) after
    /// it: each loads and stores the whole flock, so where both run, one kernel for the two
    /// saves one of them (ADR 0510). The steer's buffers and the hits' front are still bound on
    /// its encoder.
    private static func kernel(outlines: Bool) -> String {
        """
        kernel void \(name(outlines: outlines))(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]], device float4 *previous [[buffer(4)]],
            device half4 *lights [[buffer(5)]], constant Shock *shocks [[buffer(6)]],
            texture3d<float, access::sample> hitFront [[texture(7)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            float4 stored = positions[id];
            float4 moving = velocities[id];
            float3 place = stored.xyz;
            float3 v = moving.xyz;
            edgePatched(place, v, moving.w, previous[id], float(lights[id].a), identity, u,
                        shocks, hitFront);
            \(outlines ? "outlined(place, v, stored.w, u);" : "")
            positions[id] = float4(place, stored.w);
            velocities[id] = float4(v, moving.w);
        }
        """
    }
}
