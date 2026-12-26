import Choreography
import Metal
import simd

/// The flock's own time (ADR 0547): some particles take only a share of each step, so they go on
/// from where they were at the speed they had when it is whole again. Two passes round the steer
/// and all after it. The first, before the steer, works out each particle's share from its place,
/// its number and the director's frames, the region caught (`CatchRelease`), the stillness that
/// spreads (`SpreadingFreeze`) and the rest quiet music brings (`QuietRest`), and keeps it with the velocity it had. The second takes back the
/// rest of the step's change of place and velocity. A particle a hit lights takes its step whole,
/// so a hit lands at full strength in a held region and frees it where it strikes. Where a step
/// steers a part of the flock, the parts that only move on are held back where they are moved
/// (`CarriedFlock`). Runs only while a frame holds something.
enum LocalTimeShaders {
    /// Each particle's velocity before the step and its share, and the passes' lanes: slots no
    /// other pass on the steer's encoder takes.
    static let index = 18
    static let lanesIndex = 19

    /// The hit's light on a particle from which it starts to take its step whole, and does.
    static let struck: ClosedRange<Float> = 0.12...0.5

    /// The lanes, for a pass over the particles steered this step or over those that `coasts`; or
    /// before the steer moves on a half that is a step behind, which it `catchesUp`.
    static func lanes(
        _ caught: CatchRelease.Frame, _ rest: QuietRest.Frame, _ freeze: SpreadingFreeze.Frame,
        coasts: Bool = false, catchesUp: Bool = false
    ) -> [SIMD4<Float>] {
        [
            SIMD4(caught.way, caught.amount),
            SIMD4(caught.edge, caught.least, caught.movers, caught.seed + caught.drifted),
            SIMD4(rest.amount, rest.least, rest.movers, rest.seed + rest.drifted),
            SIMD4(freeze.amount, freeze.least, freeze.movers, coasts ? 1 : catchesUp ? -1 : 0),
        ]
    }

    static let source = """
        // The share of its step a particle takes at `q`, in body radii from the bound's middle.
        static float localTimeOf(float3 q, uint identity, constant float4 *lanes) {
            float share = 1.0;
            float caught = lanes[0].w;
            if (caught > 0.0 && random01(identity * 37u + 547u) >= lanes[1].z) {
                float phase = lanes[1].w;
                // Three sizes of noise bend the side it lies on, so its edge is torn.
                float field = 0.85 * dot(q, lanes[0].xyz)
                    + 0.42 * organicWave(1.7 * q, 0.0, phase)
                    + 0.2 * organicWave(4.6 * q.yzx, 0.0, phase + 3.0)
                    + 0.16 * (random01(identity * 41u + 11u) - 0.5);
                float inside = smoothstep(lanes[1].x - 0.16, lanes[1].x + 0.16, field);
                float least = lanes[1].y * (0.4 + 1.2 * random01(identity * 43u + 5u));
                share = 1.0 - caught * inside * (1.0 - least);
            }
            float rest = lanes[2].x;
            if (rest > 0.0) {
                float own = random01(identity * 59u + 548u);
                if (own >= lanes[2].z) {
                    // Each patch and each particle settles at a depth of its own.
                    float wave = saturate(0.5 + 0.4 * organicWave(1.4 * q, 0.0, lanes[2].w));
                    float own2 = random01(identity * 61u + 7u);
                    float settled = smoothstep(0.0, 0.5, 1.4 * rest - 0.45 * own2 - 0.45 * wave);
                    share *= 1.0 - settled * (1.0 - lanes[2].y * (0.5 + own2));
                }
            }
            return share;
        }

        // The share of a step the particle `identity` takes, `was` its place before it and `lit` the
        // hit's light on it, 1 with nothing held.
        static float localShare(float3 was, uint identity, float lit, constant float4 *lanes,
                                texture3d<float, access::sample> freeze,
                                constant FlockUniforms &u) {
            if (lanes[0].w <= 0.0 && lanes[2].x <= 0.0 && lanes[3].x <= 0.0) return 1.0;
            float3 q = (canvasIn(was, u) - canvasIn(u.thrown.xyz, u)) / max(u.reach.x, 1e-3);
            float share = localTimeOf(q, identity, lanes);
            // The stillness that spreads (ADR 0589), whose movers are the region's.
            if (lanes[3].x > 0.0 && random01(identity * 37u + 547u) >= lanes[3].z) {
                float least = lanes[3].y * (0.4 + 1.2 * random01(identity * 43u + 5u));
                share *= 1.0 - lanes[3].x * frozenAt(was, identity, freeze, u) * (1.0 - least);
            }
            return mix(share, 1.0, smoothstep(\(struck.lowerBound), \(struck.upperBound), lit));
        }

        // Before the steer: keeps the velocity and the share of the step of each particle it steers.
        // Or holds back the parts of the flock that `carryFlock` moved on with no forces. The steer
        // moves a particle a step behind on by all of that step (`gridShift`), so what is held back of
        // it is taken off its place first.
        kernel void noteLocalTime(device float4 *positions [[buffer(0)]],
                                  const device float4 *velocities [[buffer(1)]],
                                  constant FlockUniforms &u [[buffer(2)]],
                                  const device float4 *previous [[buffer(4)]],
                                  const device half4 *lights [[buffer(5)]],
                                  const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                  device half4 *kept [[buffer(\(index))]],
                                  constant float4 *lanes [[buffer(\(lanesIndex))]],
                                  texture3d<float, access::sample> freeze
                                      [[texture(\(SpreadingFreezeShaders.beforeIndex))]],
                                  uint id [[thread_position_in_grid]]) {
            bool coasting = lanes[3].w > 0.5;
            if (!coasting) id = turnsAt(id, u);
            if (id >= uint(u.grid.w) || (coasting && !partCoasts(id, u))) return;
            float4 stored = positions[id];
            float3 late = coasting ? 0.0 : velocities[id].xyz * u.gridShift.w;
            float3 was = coasting ? previous[id].xyz : stored.xyz + late;
            // A solo piano's note wakes its place as a hit does (ADR 0593).
            float lit = max(float(lights[id].a), noteWakes(was, u));
            float share = localShare(was, identities[id], lit, lanes, freeze, u);
            if (!coasting) {
                kept[id] = half4(half3(velocities[id].xyz), half(share));
                if (lanes[3].w < -0.5 && share < 1.0 && u.gridShift.w > 0.0) {
                    positions[id].xyz = stored.xyz - late * (1.0 - share);
                }
            } else if (share < 1.0) positions[id] = float4(mix(was, stored.xyz, share), stored.w);
        }

        // After the steer and its passes: what a particle at `was` before the step, `kept` its
        // velocity and share then, takes of the step.
        static void localTimed(thread float3 &place, thread float3 &v, float3 was, half4 kept) {
            float share = float(kept.w);
            if (share >= 1.0) return;
            place = mix(was, place, share);
            v = mix(float3(kept.xyz), v, share);
        }

        """
}

/// Each particle's velocity and share of the step, made the first time something is held and
/// again for another count of particles. Written and read within a step, so a sort needn't move
/// it.
struct LocalTime {
    private(set) var kept: MTLBuffer?
    /// One over the last step's seconds while the passes ran in it, else -1 where the draws still
    /// read the streaks of a change of speed (`SpeedTrailShaders`), 0 otherwise.
    fileprivate(set) var rate: Float = 0

    /// Whether the passes run for the uniforms `u` and `direction`.
    func runs(_ u: FlockUniforms, _ direction: Direction?) -> Bool {
        kept != nil && u.motion.x > 0 && Self.holds(direction)
    }

    fileprivate static func holds(_ direction: Direction?) -> Bool {
        direction.map { $0.catching.amount > 0 || $0.resting.amount > 0 || $0.freeze.amount > 0 }
            == true
    }

    fileprivate mutating func make(_ device: MTLDevice, capacity: Int) {
        let length = capacity * 4 * MemoryLayout<UInt16>.stride
        guard kept?.length != length else { return }
        kept = device.makeBuffer(length: length, options: .storageModePrivate)
    }
}

extension FlockRenderer {
    /// Makes the passes' buffer where this step holds something, and tells the draws of the step
    /// how fast its particles really went. A step of zero draws the last one's again.
    func prepareLocalTime(_ uniforms: inout FlockUniforms) {
        // Here, since the pass that steps the grid doesn't run once nothing is held.
        if (direction?.freeze.amount ?? 0) <= 0 { freezeGrid.rest() }
        let built =
            pipelines.optional[.noteLocalTime] != nil
            && pipelines.optional[.localTimeParticles] != nil
        if built, uniforms.motion.x > 0, LocalTime.holds(direction) {
            localTime.make(device, capacity: capacity)
        }
        if uniforms.motion.x > 0 {
            localTime.rate =
                built && localTime.runs(uniforms, direction)
                ? 1 / uniforms.motion.x : trailsSpeeds ? -1 : 0
        }
        uniforms.densityDrag.w = localTime.rate
    }

    /// Keeps the velocity and share of the step of each particle steered, on the steer's encoder
    /// before the steer; the parts that only move on are held back as they move (`CarriedFlock`).
    func encodeLocalTime(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard steering.densityDrag.w > 0, localTime.runs(steering, direction), let direction else {
            return
        }
        bindLocalTime(encoder, steering, catchesUp: true)
        encodeShares(encoder, steering)
        guard steering.dense.w > 0 else { return }
        let lanes = LocalTimeShaders.lanes(
            direction.catching, direction.resting, direction.freeze, coasts: true)
        if carried.waits {
            carried.holds(lanes, freeze: freezeGrid.state)
        } else {
            encodeHeldBack(encoder, lanes, freezeGrid.state)
        }
    }

    /// Keeps the velocity and share of each particle of the part that `u`, bound, steps or
    /// strikes, the lanes bound.
    func encodeShares(_ encoder: MTLComputeCommandEncoder, _ u: FlockUniforms) {
        encoder.setBuffer(localTime.kept, offset: 0, index: LocalTimeShaders.index)
        encodePass(.noteLocalTime, encoder, threads: HalfSteer.partThreads(u))
    }

    /// Binds the lanes of the flock's own time and its freeze; with nothing held, lanes of zeros.
    func bindLocalTime(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, catchesUp: Bool = false
    ) {
        let held = localTime.runs(steering, direction) ? direction : nil
        LocalTimeShaders.lanes(
            held?.catching ?? .init(), held?.resting ?? .init(), held?.freeze ?? .init(),
            catchesUp: catchesUp
        ).withUnsafeBytes {
            encoder.setBytes(
                $0.baseAddress!, length: $0.count, index: LocalTimeShaders.lanesIndex)
        }
        encoder.setTexture(freezeGrid.state ?? grid, index: SpreadingFreezeShaders.beforeIndex)
    }

    /// Holds back the parts of the flock that `carryFlock` moved on, by `lanes`.
    func encodeHeldBack(
        _ encoder: MTLComputeCommandEncoder, _ lanes: [SIMD4<Float>], _ freeze: MTLTexture?
    ) {
        encoder.setBuffer(localTime.kept, offset: 0, index: LocalTimeShaders.index)
        lanes.withUnsafeBytes {
            encoder.setBytes(
                $0.baseAddress!, length: $0.count, index: LocalTimeShaders.lanesIndex)
        }
        encoder.setTexture(freeze ?? grid, index: SpreadingFreezeShaders.beforeIndex)
        encodePass(.noteLocalTime, encoder)
    }
}
