import Choreography
import Metal
import simd

/// What hugs a dense shape seen from far off (ADR 0604). The owner: "i don't like the fuzz of particles
/// that stick around the dense ringed shape and make it look set apart from the background. at this
/// scale, i'd like to see more particles escaping the dense shape and intereact with the background
/// sometimes".
///
/// A pass over the flock's list after the steer. It leaves alone what is dense and what has nothing
/// dense near it. The rest is the fuzz: a slow field in patches, which nothing counts, says for each
/// part of it whether it goes back into the shape or lifts off it in a stream. Forces alone (rule 17), slow
/// ones that no hit starts. It runs by how small the body is on the screen, and never close to.
enum FuzzHome {
    /// The density, in the settling density's, under which a particle is loose, and what stands
    /// near it for it to be fuzz.
    static let loose: Float = 0.7
    static let dense: Float = 1.1
    /// How far off a dense part still has fuzz, in body radii.
    static let near: Float = 0.3
    /// How fast it goes home and lifts off, in body radii a second, and how fast it takes that up.
    static let homePace: Float = 0.55
    static let awayPace: Float = 0.38
    static let grip: Float = 2.4

    static func runs(_ u: FlockUniforms) -> Bool { u.pulse.z > 0 }

    static let source = """
        kernel void fuzzParticles(device float4 *positions [[buffer(0)]],
                                  device float4 *velocities [[buffer(1)]],
                                  constant FlockUniforms &u [[buffer(2)]],
                                  texture3d<float, access::sample> atlas [[texture(0)]],
                                  texture3d<float, access::sample> field [[texture(1)]],
                                  const device uint *identities
                                      [[buffer(\(ParticleSort.identitiesIndex))]],
                                  const device uint *packed [[buffer(\(PackedFlock.index))]],
                                  uint index [[thread_position_in_grid]]) {
            uint drawn = uint(u.grid.w);
            uint id = u.dense.w > 0.0 ? listedAt(index, packed, drawn) : index;
            if (id >= drawn) return;
            float4 moving = velocities[id];
            float settle = u.steer.z;
            float loose = 1.0 - smoothstep(0.35 * \(loose) * settle, \(loose) * settle, moving.w);
            uint identity = identities[id];
            if (loose <= 0.0 || (u.swim.x > 0.0 && swims(identity, u))) return;
            float4 stored = positions[id];
            if (u.world.x > 0.0 && worldGoes(identity, stored.xyz, moving.xyz, u)) return;
            // Toward the dense, and whether it is near.
            float3 slope = densityAt(stored.xyz, field, u).xyz;
            float steep = length(slope);
            if (steep <= 1e-4) return;
            float3 toward = slope / steep;
            float reach = u.reach.x;
            float stands = max(
                densityAt(stored.xyz + canvasOut(0.4 * \(near) * reach * toward, u), atlas, u).a,
                densityAt(stored.xyz + canvasOut(\(near) * reach * toward, u), atlas, u).a);
            float hugs = loose * smoothstep(0.5 * \(dense) * settle, \(dense) * settle, stands);
            if (hugs <= 0.0) return;
            float one = random01(identity * 53u + 0x0604u);
            float3 q = canvasIn(stored.xyz, u) / reach;
            // Where a slow field is high it lifts off, along a flow, so in streams; elsewhere home.
            float clock = 0.07 * u.motion.w;
            float patches = organicWave(1.7 * q, clock, 3.0) + 0.5 * organicWave(3.1 * q, clock, 8.0);
            float away = smoothstep(0.45, 0.85, patches + 0.35 * (one - 0.5));
            float3 flow = organicWave3(1.3 * q + 5.0, clock);
            flow -= dot(flow, toward) * toward;
            float room = 1.0 - smoothstep(0.95, 1.2, length(q));
            float3 want = reach * mix(\(homePace) * (0.6 + 0.8 * one) * toward,
                                      \(awayPace) * (0.5 + one) * (0.9 * flow - room * toward), away);
            float dt = u.motion.x;
            float take = u.pulse.z * hugs * (1.0 - exp(-\(grip) * dt));
            float3 change = take * (canvasOut(want, u) - moving.xyz);
            velocities[id].xyz = moving.xyz + change;
            positions[id].xyz = stored.xyz + change * (dt - u.dense.z);
        }

        """
}

extension FlockRenderer {
    /// The fuzz of a dense shape seen from far off, over the flock's list right after the steer.
    func encodeFuzz(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard FuzzHome.runs(steering), steering.motion.x > 0 else { return }
        encodePass(
            .fuzzParticles, encoder,
            threads: steering.dense.w > 0 ? PackedFlock.threads(share: 1, of: steering) : nil)
    }
}
