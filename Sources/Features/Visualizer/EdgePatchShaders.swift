import Choreography
import simd

/// Edge Patches (ADR 0491): the share of a hit a particle on the flock's outline keeps, by which
/// the steer scales the shocks' shells, the kick's wave and thump and the kick's throw, and the
/// top speed it slows a particle that keeps less than the whole to (`edgeSlowed`; rule 17: it only
/// scales what exists). The share is a mask over the directions from the bound's centre: `count`
/// soft caps drawn from the director's seed, each with its own strength, their edges bent by a
/// slow warp of the direction so none reads as a circle; outside them a particle keeps `floor` of
/// the push. The caps together cover about the director's share (`EdgePatches`); past its usual
/// third the mask rises toward 1 everywhere, the whole outline. The light on a hit stays whole. A
/// pass of its own took the share back until ADR 0569: it worked every push out a second time.
/// With Edge Patches 0, or the director off, every lane is 0 and the share is 1.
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

        // The velocity `v` of a particle numbered `number` that keeps less than the whole push,
        // held to the top speed it keeps: `lit` is the hit's light on it, its kept share, `added`
        // the speed the kick adds and `swelled` the snare, the hat and the breath. A shape's
        // hold, a build's rise and a macro-event don't raise it, which holds a calm body and a
        // shape to their slow pace. One no hit lights or lifts is left.
        static float3 edgeSlowed(float3 v, float lit, float speedFactor, float added,
                                 float swelled, float number, constant FlockUniforms &u) {
            float lift = u.hits.y * lit;
            if (lift <= 0.0 && added <= 0.0) return v;
            float given = accentGiven(lit, u);
            float factor = givenBack(speedFactor, u.densityDrag.y * given);
            float top = u.motion.y * factor * (1.0 + lift) + added + swelled;
            // Under the soft limits a fast share runs past it, as in the steer.
            if (u.limits.y > 0.5) {
                top *= softCeiling(number, (1.0 + lift) * u.softSpeed.w,
                                   givenBack(u.softSpeed.y, u.densityDrag.z * given), u);
            }
            float speed = length(v);
            return speed > top ? v * (top / speed) : v;
        }

        """
}
