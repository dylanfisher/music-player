import Choreography
import Metal

/// The flock split into its swimmers and its body, so each steps in a kernel run over its own
/// particles alone (ADR 0508). A SIMD group runs what any of its lanes runs, and the swimmers are
/// picked by hash, so with a tenth of the flock released almost every group ran both kernels
/// whole. A pass before the steer writes the particles' indices, the swimmers' from the front of
/// the list and the body's from its back, and past its end those out in the larger world
/// (`LargerWorldGrid`), at most one in seven and picked by hash too; the order within any changes
/// nothing, since a particle's step reads only the grids and itself. Where a step takes a part of the
/// flock (`HalfSteer`), the list holds that part (`CarriedFlock` moves the others on).
enum PackedFlock {
    static let index = 23
    /// The list's first words: the swimmers, the body's particles and those out in the larger world
    /// written so far.
    static let header = 3
    /// The most of the flock that may be out there.
    static let mostOut = LargerWorld.most + SmallFlocks.mostExtra

    static func buffer(_ device: MTLDevice, capacity: Int) throws -> MTLBuffer {
        guard
            let made = device.makeBuffer(
                length: (header + capacity + threads(share: mostOut, of: capacity))
                    * MemoryLayout<UInt32>.stride,
                options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the list of the flock.") }
        return made
    }

    /// The threads that cover a `share` of `count` particles picked by hash: its mean and eight
    /// standard deviations. The kernel stops at how many there are.
    static func threads(share: Float, of count: Int) -> Int {
        let (share, count) = (Double(min(max(share, 0), 1)), Double(count))
        return Int(min(count, share * count + 8 * (share * (1 - share) * count).squareRoot() + 1))
    }

    /// The threads that cover a `share` of the particles a step of `u` takes, one part
    /// where the flock steps in parts (`HalfSteer`).
    static func threads(share: Float, of u: FlockUniforms) -> Int {
        threads(share: share * HalfSteer.share(u), of: Int(u.grid.w))
    }

    /// Whether a step of `u` runs over the list: any swim, the flock steps in parts, or some are out
    /// in the larger world (ADR 0573) or in flocks that live by themselves (ADR 0629), whom only the
    /// list leaves out of the steer.
    static func runs(_ u: FlockUniforms) -> Bool {
        u.swim.x > 0 || u.dense.w > 0 || FlockRenderer.hasWorld(u) || TemperField.runs(u)
    }

    static let source = """
        kernel void clearPacked(device uint *packed [[buffer(\(index))]],
                                uint id [[thread_position_in_grid]]) {
            if (id < \(header)u) packed[id] = 0u;
        }

        // The particle a pass over every listed one takes at `at`, the swimmers first, or one past
        // the drawn at the list's end.
        static uint listedAt(uint at, const device uint *packed, uint drawn) {
            if (at < packed[0]) return packed[\(header) + at];
            uint back = at - packed[0];
            return back < packed[1] ? packed[\(header) + drawn - 1u - back] : drawn;
        }

        // Whether particle `identity` takes the crowd's own balance on every step, not at its
        // turn's: it is stiff over a few cells, and over a whole turn at once it overshot into
        // knots in rows along the grid (ADR 0558). Not where a shape, a macro-event, the mirror
        // or a mingle has a say in it, which the steer alone knows, nor for a swimmer, which
        // has a balance of its own, or while a region's time is held.
        static bool balancesEachStep(uint identity, constant FlockUniforms &u) {
            bool shaped = u.shapeWeights.x + u.shapeWeights.y > 0.0
                && (u.organicA.x > 0.0 || float(identity) < u.shapeWeights.w * u.grid.w);
            return u.dense.w > 0.0 && !shaped && u.macro.x <= 0.0 && u.fold.x <= 0.0
                && u.mingle.y <= 0.0 && u.densityDrag.w <= 0.0
                && !(u.swim.x > 0.0 && swims(identity, u));
        }

        // The steps' shares of that balance block `id`'s particles take in this one: 1, or on a fast
        // display 2 in every other step from their turn on, as often as a 60 Hz display steps, so
        // half the crowd's cells are read and half its speeds written (ADR 0595).
        constant float longestPaired = \(TrailTurns.longest);
        static float balanceShares(uint id, constant FlockUniforms &u) {
            uint2 part = uint2(uint(u.dense.w)) / uint2(\(HalfSteer.laneParts)u, 1u);
            part.y %= \(HalfSteer.laneParts)u;
            if (part.x % 2u != 0u || u.motion.x - u.dense.z >= longestPaired) return 1.0;
            uint since = part.x + part.y - id / \(HalfSteer.block)u % part.x;
            return since % 2u == 0u ? 2.0 : 0.0;
        }

        // A step of `dt` of that balance on a particle at `p` going at `v`, as the steer's own:
        // cohesion where it is sparser than the flock settles at, separation where denser.
        static float3 balanced(float3 p, float3 v, float dt,
                               texture3d<float, access::sample> atlas,
                               texture3d<float, access::sample> field, constant FlockUniforms &u) {
            float density = densityAt(p, atlas, u).a;
            float settle = u.steer.z;
            float crowding = (settle - density) / max(settle, density);
            float pull = (crowding > 0.0 ? u.steer.y : u.flock.x) * (1.0 - u.formFirm.w)
                * (u.limits.y > 0.5 ? u.softSpeed.y : 1.0);
            float3 gone = v + dt * pull * crowding * densityAt(p, field, u).xyz / (density + 1.0);
            // Speed it adds past the cell's own pace eases off, as the steer's does.
            float pace = max(length(v), u.motion.y * densityDragOf(density, u));
            float speed = length(gone);
            if (speed <= pace) return gone;
            return gone * ((pace + (speed - pace) * exp(-softPaceRate * dt)) / speed);
        }

        // The particle the thread `id` of a pass over one part of the flock takes: the threads run
        // over the part's own blocks alone.
        static uint turnsAt(uint id, constant FlockUniforms &u) {
            if (u.dense.w <= 0.0) return id;
            uint2 part = uint2(uint(u.dense.w)) / uint2(\(HalfSteer.laneParts)u, 1u);
            return id + (id / \(HalfSteer.block)u * (part.x - 1u)
                         + part.y % \(HalfSteer.laneParts)u) * \(HalfSteer.block)u;
        }

        // The share of its velocity a particle moved at in the last step, 1 but where its own time
        // runs slower (ADR 0547), so a held one's streak is as short as its step. Its slow trail reads
        // the velocity still: read slowed, a caught region would draw trails it hadn't.
        static float movedShare(float3 v, float3 p, float3 before, constant FlockUniforms &u) {
            if (u.densityDrag.w <= 0.0) return 1.0;
            return min(length(p - before) * u.densityDrag.w / max(length(v), 1e-6), 1.0);
        }

        // The seconds particle `id` is behind the rest (`CarriedFlock.Behind`): `behind`'s x in the
        // half its y numbers.
        static float secondsBehind(uint id, constant float2 &behind) {
            return float(id / \(HalfSteer.block)u % 2u) + 1.0 == behind.y ? behind.x : 0.0;
        }

        """
        + pack(tempers: false) + TemperShaders.membership + pack(tempers: true)

    /// The list's kernel, or with those of a temper of their own (ADR 0629) in a list apart, in
    /// `packTempers`: without it no kernel reads the tempers.
    private static func pack(tempers: Bool) -> String {
        """
        // Each SIMD group takes its swimmers' and its body's places in the list at once.
        kernel void \(tempers ? "packTempers" : "packFlock")(device atomic_uint *counts [[buffer(\(index))]],
                              constant FlockUniforms &u [[buffer(2)]],
                              const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                              const device float4 *positions [[buffer(0)]],
                              const device float4 *velocities [[buffer(1)]],
                              const device half4 *lights [[buffer(5)]],
                              \(tempers ? TemperShaders.packArguments : "")
                              uint id [[thread_position_in_grid]]) {
            id = turnsAt(id, u);
            device uint *list = reinterpret_cast<device uint *>(counts) + \(header);
            uint drawn = uint(u.grid.w);
            bool held = id < drawn;
            \(tempers ? TemperShaders.packs : "")
            // One out in the larger world steps in a kernel of its own (ADR 0573).
            bool out = held && u.world.x > 0.0
                && worldTakes(identities[id], positions, velocities, lights, id, u);
            held = held && !out;
            bool swimmer = held && swims(identities[id], u);
            uint3 one = uint3(swimmer, held && !swimmer, out);
            uint3 before = simd_prefix_exclusive_sum(one);
            uint3 all = simd_sum(one);
            uint3 base = 0u;
            if (simd_is_first()) {
                for (uint kind = 0; kind < 3u; kind++) {
                    if (all[kind] == 0u) continue;
                    base[kind] = atomic_fetch_add_explicit(&counts[kind], all[kind],
                                                           memory_order_relaxed);
                }
            }
            base = simd_broadcast_first(base) + before;
            if (swimmer) list[base.x] = id;
            else if (held) list[drawn - 1u - base.y] = id;
            else if (out) list[drawn + base.z] = id;
        }

        """
    }
}

extension FlockRenderer {
    /// The body's step on the steer's encoder, its buffers bound; when any swim, after the list.
    func encodeBodyStep(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        splat.finite.encode(encoder)
        if localTime.runs(steering, direction) { encodeFreeze(encoder, steering) }
        encodeStrike(encoder, steering)
        encodePacked(encoder, steering)
        encodeWorld(encoder, steering)
        encodeTempered(encoder, steering)
        encodeLocalTime(encoder, steering)
        let held = steerKernel?(pipelines, steering).map { ($0, false) }
        let (kernel, isPacked) = held ?? pipelines.leanSteer(for: steering)
        encoder.setComputePipelineState(kernel)
        let share = 1 - steering.swim.x
        dispatch(
            encoder, kernel,
            threads: isPacked ? PackedFlock.threads(share: share, of: steering) : nil)
    }

    private func encodePacked(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        carried.stepped(steering, waits: !carried.isOff && steering.dense.w > 0)
        encoder.setBuffer(packed, offset: 0, index: PackedFlock.index)
        guard PackedFlock.runs(steering) else { return }
        if TemperField.runs(steering) {
            encodeTemperList(encoder, steering)
        } else {
            encodeList(encoder, steering)
        }
        if steering.dense.w > 0, carried.isOff { encodeCarry(encoder) }
    }
    /// Lists the part of the flock the step of `u`, bound, takes.
    func encodeList(_ encoder: MTLComputeCommandEncoder, _ u: FlockUniforms) {
        encoder.setBuffer(packed, offset: 0, index: PackedFlock.index)
        encodePass(.clearPacked, encoder, threads: PackedFlock.header)
        encodePass(.packFlock, encoder, threads: HalfSteer.partThreads(u))
    }
}
