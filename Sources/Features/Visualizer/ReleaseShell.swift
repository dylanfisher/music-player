import Choreography
import Metal
import simd

/// A release that takes the body's outer shell alone (`Direction.releaseReach`, a crash's, ADR
/// 0471): a pass after the steer that gives each particle of the shell the throw the steer gives
/// the whole body for any other release (`BuildRise.releaseThrow`), by its own strength (rule
/// 17). The steer then only lets the thrown past the top speed. A pass of its own, so the steer
/// kernels are the ones they were: scaling the throw inside them moved their rounding (ADR 0378).
/// It runs only while such a release does.
enum ReleaseShell {
    /// How the shell comes in with depth, in shares of the distance from the bound's centre it
    /// starts at: none within `shell.none` of it, whole past `shell.whole`. That distance moves
    /// by up to `lobes` of itself round the body and `ragged` with each particle's own number,
    /// so the shell is uneven and has no surface of its own.
    static let shell: (none: Float, whole: Float) = (0.75, 1.2)
    static let lobes: Float = 0.35
    static let ragged: Float = 0.15
    /// How much harder than a whole body's a release only skin deep pushes, less the deeper it
    /// goes: the bound's spring and its band hold the shell where the core has room to move.
    static let push: Float = 3
    /// The body's edge as a share of the radius that holds `CameraFloor.reachShare` of its
    /// light: an even ball's.
    static let edge: Float = 1.08
    /// The share of the push the steer gives the whole body, too little to see: over 0 only so
    /// that it lets the thrown past the top speed.
    static let trace: Float = 1e-3

    /// `BuildRise.release`'s lane for a release going `reach` deep into a body whose edge is
    /// `radius` out: x the steer's trace of the push, z the distance from the bound's centre the
    /// shell starts at. The whole body's lane at a `reach` of 1, or with no radius.
    static func lane(
        _ release: Float, number: UInt32, reach: Float, radius: Float
    ) -> SIMD4<Float> {
        let skin = min(max(1 - reach, 0), 1)
        guard skin > 0, radius > 0 else { return BuildRise.release(release, number: number) }
        var lane = BuildRise.release(release * (1 + push * skin), number: number)
        lane.x *= trace
        if release > 0 { lane.z = skin * radius }
        return lane
    }

    /// Whether the pass runs for the uniforms `u`.
    static func runs(_ u: FlockUniforms) -> Bool { u.release.z > 0 }

    static let source = """
        // The share of the shell's throw particle `identity` at `p` takes: easing in with its
        // distance from the bound's centre about `u.release.z`, which three low waves round the
        // body and its own number move.
        static float releaseShell(float3 p, uint identity, constant FlockUniforms &u) {
            float3 from = p - u.thrown.xyz;
            float r = length(from);
            float3 d = from / max(r, 1e-4);
            float turn = 2.4 * u.release.w;
            float lobes = (sin(2.7 * dot(d, float3(0.48, 0.80, -0.36)) + turn)
                           + sin(3.7 * dot(d, float3(-0.83, 0.21, 0.52)) + 1.7 * turn)
                           + sin(4.9 * dot(d, float3(0.27, -0.56, 0.78)) + 2.3 * turn))
                * (1.0 / 3.0);
            float own = random01(identity * 61u + 5u) - 0.5;
            float start = u.release.z * (1.0 + \(lobes) * lobes + 2.0 * \(ragged) * own);
            return smoothstep(\(shell.none) * start, \(shell.whole) * start, r);
        }

        // The pass, on every particle, a swimmer by the share of a burst it feels.
        kernel void releaseShellParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            float4 stored = positions[id];
            float share = releaseShell(stored.xyz, identity, u);
            if (u.swim.x > 0.0 && swims(identity, u)) {
                share *= \(SwimmerFeel.burst) * u.swimFeel.x;
            }
            if (share <= 0.0) return;
            float dt = u.motion.x;
            float3 thrown = releaseThrow(stored.xyz, identity, u).xyz;
            float3 change = share * \(1 / trace) * dt * thrown;
            velocities[id].xyz += change;
            positions[id] = float4(stored.xyz + change * dt, stored.w);
        }

        """
}

extension FlockRenderer {
    /// The shell's pass (`ReleaseShell`) on the steer's encoder, its buffers bound, when it runs.
    func encodeReleaseShell(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard ReleaseShell.runs(steering) else { return }
        encoder.setComputePipelineState(pipelines.releaseShellPipeline)
        dispatch(encoder, pipelines.releaseShellPipeline)
    }
}
