import Choreography
import simd

/// Rift punches in Metal (ADR 0499, `RiftPunches`): a pass after the steer that pushes each
/// particle near a rift away from the rift's spine, a short bent line, as forces (rule 17).
/// The width the push reaches and its strength follow a noise of place, so the opening's edge
/// is torn and no two rifts are alike; the push leaves out most of its share along the
/// particle's own flow, so the opening stretches along the flow; and each particle takes its
/// own share of it by its number, so a part of the body parts and none moves as one sheet.
/// What a punch reaches is struck a little, which lifts its top speed as a hit does. A pass of
/// its own, so the steer kernel is the one it was: with Rift Punches 0 the lane is 0, the
/// steer keeps the piano's glint and punch pushes, and the pass doesn't run.
enum RiftPunchShaders {
    /// A rift's push at strength 1, in u/s².
    static let push: Float = 10
    /// The tearing noise's cells per body radius, and how far it is stretched about its middle
    /// before it is clamped to 0 to 1: the two octaves' sum seldom leaves 0.25 to 0.75.
    static let tear: Float = 3.5
    static let stretch: Float = 2.5
    /// The share of a rift's width and push a particle has where the noise is 0; at 1 it has
    /// twice the width's share less this.
    static let least: Float = 0.4
    /// The share of the push along the particle's own flow that is left out.
    static let across: Float = 0.7
    /// The least and the span of each particle's own share of the push.
    static let ownLeast: Float = 0.6
    static let ownSpan: Float = 0.8
    /// The hit a punch gives what it reaches at its middle.
    static let hit: Float = 0.5

    /// `FlockUniforms.riftPunch` and `rifts` for Rift Punches `lever` and the director's
    /// `frame`, its places turned into the world about the body's `centre` of radius `reach`
    /// on the camera's `right`, `up` and `look`: the lane's x the lever, y the noise's cells
    /// per unit; each rift its middle and push, its long way and half length, its bend, and
    /// its width, seed and hit. All 0, which runs nothing, at the lever's 0.
    static func uniforms(
        lever: Float, frame: RiftPunches.Frame, centre: SIMD3<Float>, reach: Float,
        right: SIMD3<Float>, up: SIMD3<Float>, look: SIMD3<Float>
    ) -> (SIMD4<Float>, FlockUniforms.Rifts) {
        var lanes = [SIMD4<Float>](repeating: .zero, count: 4 * RiftPunches.slots)
        guard lever > 0, reach > 0 else { return (.zero, rifts(lanes)) }
        func world(_ way: SIMD3<Float>) -> SIMD3<Float> {
            Self.world(way, right: right, up: up, look: SIMD4(look, 0))
        }
        for (index, rift) in frame.rifts.prefix(RiftPunches.slots).enumerated()
        where rift.strength > 0 {
            lanes[4 * index] = SIMD4(centre + reach * world(rift.place), push * rift.strength)
            lanes[4 * index + 1] = SIMD4(simd_normalize(world(rift.axis)), reach * rift.length)
            lanes[4 * index + 2] = SIMD4(reach * world(rift.bend), 0)
            lanes[4 * index + 3] = SIMD4(reach * rift.width, rift.seed, hit * rift.punch, 0)
        }
        return (SIMD4(lever, tear / reach, 0, 0), rifts(lanes))
    }

    /// `way` on the camera's frame, across, up and toward the eye, in the world.
    static func world(
        _ way: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, look: SIMD4<Float>
    ) -> SIMD3<Float> {
        right * way.x + up * way.y - SIMD3(look.x, look.y, look.z) * way.z
    }

    private static func rifts(_ l: [SIMD4<Float>]) -> FlockUniforms.Rifts {
        (
            l[0], l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11], l[12], l[13],
            l[14], l[15]
        )
    }

    /// Whether the pass runs for the uniforms `u`: the lever on and a rift pushing.
    static func runs(_ u: FlockUniforms) -> Bool {
        u.riftPunch.x > 0
            && (u.rifts.0.w > 0 || u.rifts.4.w > 0 || u.rifts.8.w > 0 || u.rifts.12.w > 0)
    }

    static let source = """
        static float partNoise(float3 x, uint seed);

        // The pass: each particle but a swimmer near a rift is pushed away from its spine,
        // a step of it, at the place the steer moved it to.
        kernel void riftParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]], device half4 *lights [[buffer(5)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            uint identity = identities[id];
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            float3 p = positions[id].xyz;
            float3 v = velocities[id].xyz;
            float speed = length(v);
            float3 flow = speed > 1e-4 ? v / speed : float3(0.0);
            float own = \(ownLeast) + \(ownSpan) * random01(identity * 31u + 1901u);
            float3 push = float3(0.0);
            float hit = 0.0;
            for (uint index = 0; index < \(RiftPunches.slots)u; index++) {
                float4 at = u.rifts[4u * index];
                if (at.w <= 0.0) continue;
                float4 axis = u.rifts[4u * index + 1u];
                float4 bend = u.rifts[4u * index + 2u];
                float4 shape = u.rifts[4u * index + 3u];
                float3 o = p - at.xyz;
                // From the nearest point of the spine: a line bent at its middle by `bend`.
                float t = clamp(dot(o, axis.xyz) / axis.w, -1.0, 1.0);
                float3 q = o - axis.xyz * (t * axis.w) - bend.xyz * (1.0 - t * t);
                float n = saturate(0.5 + \(stretch)
                                   * (partNoise(p * u.riftPunch.y, uint(shape.y)) - 0.5));
                float width = shape.x * (\(least) + 2.0 * (1.0 - \(least)) * n);
                float near = exp(-dot(q, q) / (width * width));
                if (near < 1e-3) continue;
                float3 away = q - \(across) * dot(q, flow) * flow;
                push += at.w * own * (\(least) + (1.0 - \(least)) * n) * near * away
                    / max(length(away), 1e-4);
                hit = max(hit, shape.z * near);
            }
            if (dot(push, push) <= 0.0) return;
            float3 change = push * dt;
            velocities[id].xyz = v + change;
            positions[id] = float4(p + change * dt, positions[id].w);
            if (hit > float(lights[id].a)) lights[id].a = half(hit);
        }

        """
}
