import Choreography
import Metal
import simd

/// A flyby in Metal (ADR 0577, `FlybyPath`): the near side of the body, the more the nearer the unseen
/// mass, is drawn out into a tail that reaches toward it. Each particle has a distance of its own
/// along the tail's bent spine, few of them far, so it thins outward and ends nowhere in
/// particular; the further out, the later it follows, so the tail swings behind the mass. What may
/// leave the body (`LargerWorld.most` of the flock, ADR 0573) goes on past the old edge, in a kernel
/// over those alone; the rest stop at distances of their own short of the flock's bound. The far side
/// hardly feels it. At an amount of 0 neither runs.
enum FlybyShaders {
    static let index = 13
    /// How firmly a particle takes its speed, a second, and the fastest, in body radii a second.
    static let grip: Float = 16
    static let looseGrip: Float = 26
    static let fastest: Float = 2.4
    /// How far off the mass its pull is half as strong as beside it, in body radii.
    static let falls: Float = 1.45
    /// The share of the near side that is drawn out.
    static let share: Float = 0.5
    /// How much later each radius out follows, in `StagedImpact.Frame.along`.
    static let lag: Float = 0.3
    /// How far out the furthest go that can't leave the body, and where the tail starts.
    static let kept: Float = 1.5
    static let root: Float = 0.5

    static let source = """
        // Where the unseen mass is at `along` its way, in body radii from the body's middle.
        static float3 flybyAt(float along, constant float4 *flyby) {
            return (flyby[2].x + flyby[2].y * along * along) * flyby[0].xyz
                + flyby[2].z * along * flyby[1].xyz;
        }

        // The change of the speed `now` of particle `identity` at `p`, in body radii; `leaves` for
        // one that may go past the old edge.
        static float3 flybyPull(float3 p, float3 now, uint identity, bool leaves, float dt,
                                constant float4 *flyby) {
            uint key = identity * 59u + uint(flyby[3].x) * 7919u;
            float own = random01(key);
            float turns = random01(key + 1u);
            float along = flyby[1].w;
            float phase = flyby[3].x * 0.0137;
            float3 mass = flybyAt(along, flyby);
            float ratio = distance(p, mass) / \(falls);
            float near = 1.0 / (1.0 + ratio * ratio * ratio * ratio);
            near = smoothstep(leaves ? 0.06 : 0.1, leaves ? 0.4 : 0.55, near);
            // Uneven over the body: some of the near side hardly goes.
            float goes = \(share) * (1.0 + 0.7 * organicWave(2.6 * p, 0.0, phase));
            float taking = leaves ? 1.0 - smoothstep(0.75, 0.85, own) : smoothstep(own - 0.1, own + 0.1, goes);
            if (near * taking <= 0.0) return float3(0.0);
            // Its own distance out along the spine, few of them far.
            float reach = leaves ? mix(0.7, length(mass) - 0.1, pow(turns, 1.2))
                                 : mix(\(root), \(kept), turns * turns);
            float late = max(along - \(lag) * (reach - \(root)), -1.0);
            float3 way = normalize(flybyAt(late, flyby));
            float3 next = normalize(flybyAt(late + 0.05, flyby));
            // Never drawn back in along it.
            reach = max(reach, leaves ? 0.0 : min(dot(p, way), \(kept)));
            float wide = mix(0.36, 0.12, saturate((reach - \(root)) / 0.9));
            float3 strewn = float3(random01(key + 2u), random01(key + 3u), random01(key + 4u))
                * 2.0 - 1.0;
            // Across it they lie on a few folds that turn along its length, not round a line.
            float3 folds = organicWave3(float3(1.7 * reach, 4.0 * own, phase), 0.5 * along);
            float3 to = reach * way + wide * (0.7 * strewn * dot(strewn, strewn) + 1.1 * folds) - p;
            float far = length(to);
            float3 want = min((leaves ? 5.0 : 3.0) * far, \(fastest) * (0.5 + 0.8 * own)) * to / max(far, 1e-3)
                + reach * (next - way) * 20.0 * flyby[2].w;
            if (!leaves) want = shortOfBound(want, p, 0.9 + 0.55 * turns);
            return flyby[0].w * near * taking * (1.0 - exp((leaves ? -\(looseGrip) : -\(grip)) * dt)) * (want - now);
        }

        // A step of the flyby on particle `identity`, at the place the steer moved it to.
        static void flownPast(thread float3 &place, thread float3 &v, uint identity,
                              constant FlockUniforms &u, constant float4 *flyby) {
            float dt = u.motion.x;
            if (dt <= 0.0 || flyby[0].w <= 0.0) return;
            float radius = max(u.reach.x, 1e-3);
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / radius;
            bool leaves = flyby[3].y > 0.0 && worldRoams(identity, u);
            float3 change = flybyPull(p, canvasIn(v, u) / radius, identity, leaves, dt, flyby);
            change = canvasOut(radius * change, u);
            v += change;
            place += change * (dt - u.dense.z);
        }

        // The same on those out past the old edge, once their own kernel has moved them.
        kernel void flybyWorld(device float4 *positions [[buffer(0)]],
                               device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *flyby [[buffer(\(index))]],
                               const device uint *identities
                                   [[buffer(\(ParticleSort.identitiesIndex))]],
                               uint id [[thread_position_in_grid]]) {
            id = turnsAt(id, u);
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            if (!worldRoams(identity, u)) return;
            float3 place = positions[id].xyz;
            if (!worldFar(identity, place, u)) return;
            float3 v = velocities[id].xyz;
            flownPast(place, v, identity, u, flyby);
            positions[id].xyz = place;
            velocities[id].xyz = v;
        }

        """
}

extension FlockRenderer {
    /// The flyby's pull on what is out past the old edge, after the world's own step.
    func encodeFlybyWorld(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        let frame = stagedFrame
        guard frame.runs(.flyby) else { return }
        let lanes = stagedView.flybyLanes(frame, steering, facing: pose?.camera.facing)
        encoder.setBytes(
            lanes, length: lanes.count * MemoryLayout<SIMD4<Float>>.stride,
            index: FlybyShaders.index)
        encodePass(.flybyWorld, encoder, threads: HalfSteer.partThreads(steering))
    }
}
