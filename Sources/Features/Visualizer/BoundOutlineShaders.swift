import Choreography
import simd

/// The bound's outline in Metal (`BoundOutline`, ADR 0462): a pass after the steer that takes
/// back the sphere's spring the steer gave each particle and gives it the outline's, whose wall
/// is the sphere's scaled by the outline's radius in the particle's way, and on calm music a
/// band over that wall that bleeds a slow flock's outward speed too. A pass of its own, so the
/// steer kernel is the one it was: even a branch there that never runs moved its rounding (ADR
/// 0378). With Bound Outline 0, or the director off, every lane is 0 and the pass doesn't run.
enum BoundOutlineShaders {
    /// The amount under which the pass doesn't run, so an outline eased out after the lever or
    /// the director lets go stops costing it.
    static let least: Float = 1e-3

    /// The pass's lanes for the director's `frame`, whose amount Bound Outline already scales:
    /// the long axis and the amount; the stretch, the lobes' depth and the band a slow flock
    /// gets and how far the short axes keep the sphere's radius; the lobes' phases. All 0 at an
    /// amount of 0.
    static func uniforms(
        _ frame: BoundOutline.Frame
    ) -> (outline: SIMD4<Float>, shape: SIMD4<Float>, lobes: SIMD4<Float>) {
        let amount = frame.amount
        guard amount > Self.least else { return (.zero, .zero, .zero) }
        return (
            SIMD4(frame.axis, amount),
            SIMD4(frame.stretch, frame.lobes, BoundOutline.calmBand * amount, frame.walls),
            SIMD4(frame.phases, 0)
        )
    }

    /// Whether the pass runs for the uniforms `u`.
    static func runs(_ u: FlockUniforms) -> Bool { u.outline.w > 0 }

    static let source = """
        // The bound's radius in the way of `from`, `r` from its centre, as a share of the
        // sphere's: an ellipsoid of the same volume whose long axis is `u.outline.xyz`, or of the
        // sphere's own radius across it as far as `u.outlineShape.w`, the tunnel's walls, moved
        // in and out by three low waves round it, each with a phase of its own, so the lobes
        // are uneven and change shape as the phases drift.
        static float boundOutline(float3 from, float r, constant FlockUniforms &u) {
            float3 d = from / max(r, 1e-4);
            float amount = u.outline.w;
            float along = dot(d, u.outline.xyz);
            float longer = 1.0 + amount * u.outlineShape.x;
            float across = 1.0 - along * along;
            float ellipsoid = rsqrt(along * along / (longer * longer) 
                                    + across * mix(longer, 1.0, u.outlineShape.w));
            float3 phase = u.outlineLobes.xyz;
            float lobes = (sin(2.3 * dot(d, float3(0.48, 0.80, -0.36)) + phase.x)
                           + sin(2.9 * dot(d, float3(-0.83, 0.21, 0.52)) + phase.y)
                           + sin(1.9 * dot(d, float3(0.27, -0.56, 0.78)) + phase.z))
                * (1.0 / 3.0);
            return ellipsoid * (1.0 + amount * u.outlineShape.y * lobes);
        }

        // The band over the outline's wall for a calm flock, `u.outlineShape.z` of it: as the
        // steer's band (`boundBand`) does for a fast one, each particle's outward speed is bled
        // toward a turn-back radius of its own, by its number, inside the outline's `reach`, so
        // the particles thin out over the band instead of piling on one rim. Out along the
        // tunnel's walls the radii start at `outlineWallTurn`, so the band thins the walls'
        // ends and not the walls.
        constant float outlineWallTurn = 0.8;
        static float3 outlineBand(float3 from, float r, float3 moving, float reach, float pull,
                                  float number, float dt, constant FlockUniforms &u) {
            float own = fract(number * 5303.0);
            float along = dot(from, u.outline.xyz) / r;
            float low = mix(bandTurnLow, outlineWallTurn, u.outlineShape.w * along * along);
            float turn = reach * (low + (1.0 - low) * own * own);
            float back = bandPull * pull * max(r - turn, 0.0);
            float outward = dot(moving, from / r);
            float room = max(turn + bandStop * reach - r, 0.02 * reach);
            if (outward > 0.0) {
                back += min(outward * outward / (2.0 * room), outward / max(dt, 1e-4));
            }
            return u.outlineShape.z * back * from / r;
        }

        // The change from the sphere's spring to the outline's, and the outline's band, a step
        // of it on a particle numbered `number` at `stored` with the velocity `v`, after the
        // steer's own step. The bound's centre and scale are the steer's: a part's, thrown by a
        // kick.
        static void outlined(thread float3 &stored, thread float3 &v, float number,
                             constant FlockUniforms &u) {
            if (strandHolds(stored - u.thrown.xyz, number, u)) return; // freed (ADR 0493)
            float3 from = stored - u.thrown.xyz;
            float scale = 1.0;
            if (u.parts[0].w > 0.0) {
                uint part = min(uint(fract(number * 3571.0) * u.parts[1].w), 2u);
                from = stored - u.parts[part].xyz;
                scale = u.parts[2].w;
            }
            float r = length(from);
            if (u.thrown.w < 1.0) thrownBound(u.thrown, from, r);
            if (r < 1e-4) return;
            float soft = u.body.x;
            float wall = u.reach.x * scale * (1.0 - boundSoftStart * soft);
            float shape = boundOutline(from, r, u);
            float dt = u.motion.x;
            float3 change = boundSpring(from, r, wall, soft, u)
                - boundSpring(from, r, wall * shape, soft, u);
            float pull = u.bounds.y * (1.0 - boundSoftPull * soft);
            change -= outlineBand(from, r, v, u.reach.x * scale * shape, pull, number, dt, u);
            if (u.selfHold.x > 0.0) change *= 1.0 - u.selfHold.x;
            change *= dt;
            v += change;
            stored += change * dt;
        }

        // The pass, on every particle but a swimmer.
        kernel void outlineParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            if (u.swim.x > 0.0 && swims(identities[id], u)) return;
            float4 stored = positions[id];
            float3 place = stored.xyz;
            float3 v = velocities[id].xyz;
            outlined(place, v, stored.w, u);
            velocities[id].xyz = v;
            positions[id] = float4(place, stored.w);
        }

        """
}
