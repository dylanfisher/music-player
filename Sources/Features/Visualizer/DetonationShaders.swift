import Choreography
import Metal
import simd

/// The course of a chain of detonations on the GPU (ADR 0540, 0594; `Detonation`). In each step of
/// a chain a kernel over the density grid finds the best cell for a first blast, or on the front of
/// each blast the cells it may set off next, and a second of one thread steps the chain: it lights
/// a pocket where one was found, blows those lit on a drum's hit or by their own heat, or lets them
/// go out, and leaves each one's forces for the pass that pushes the particles.
///
/// Whether a front sets a cell off follows from how dense the flock is there and how fast the
/// front drives it outward, against a lot of the place's own for this chain, so a chain wanders,
/// branches or stops by what it finds. All of it stays on the GPU and in the step it is for: read
/// back it would come a frame or more late, and the later the busier the GPU, so one seed would no
/// longer give one run.
final class DensePockets {
    /// The buffers of the chain, of the cells found, and of what the kernels are asked.
    static let index = 26
    static let foundIndex = 27
    static let askedIndex = 28
    static let atlasIndex = 3
    /// The most pockets at once, each with two ways to spread, and the lanes of one.
    static let most = 12
    static let pocketLanes = 5
    /// The chain's pockets, as `Chain` in Metal holds them.
    let chain: MTLBuffer
    /// The best cell each way of each pocket, and the first's, as its rank and index, 0 for none.
    private let found: MTLBuffer
    private var pipelines: FlockOptionalPipelines

    init(device: MTLDevice, pipelines: FlockOptionalPipelines) throws {
        let lanes = 1 + Self.pocketLanes * Self.most
        guard
            let chain = device.makeBuffer(
                length: lanes * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared),
            let found = device.makeBuffer(
                length: (2 * Self.most + 1) * MemoryLayout<UInt32>.stride,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the chain's pockets.") }
        (self.chain, self.found, self.pipelines) = (chain, found, pipelines)
    }

    /// Finds with `pipelines`' kernels from now on.
    func use(_ pipelines: FlockOptionalPipelines) { self.pipelines = pipelines }

    /// Steps the chain `dt` seconds by `frame` over the density `atlas`, on the steer's encoder,
    /// its uniforms bound.
    func encode(
        _ encoder: MTLComputeCommandEncoder, _ frame: Detonation.Frame, dt: Float,
        atlas: MTLTexture, toEye: SIMD3<Float>, overAtlas: (MTLComputeCommandEncoder) -> Void
    ) {
        guard let finds = pipelines[.findPocket], let steps = pipelines[.stepChain] else { return }
        let asked = [
            SIMD4(dt, frame.hit, frame.heat, frame.strength),
            SIMD4(
                frame.starts ? 1 : 0, frame.spreads ? 1 : 0, frame.runs ? 1 : 0,
                frame.hasDrums ? 1 : 0),
            SIMD4(frame.force, frame.beat, frame.seed, 0), SIMD4(toEye, 0),
        ]
        encoder.setTexture(atlas, index: Self.atlasIndex)
        encoder.setBuffer(chain, offset: 0, index: Self.index)
        encoder.setBuffer(found, offset: 0, index: Self.foundIndex)
        asked.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: Self.askedIndex)
        }
        if frame.starts || frame.spreads {
            encoder.setComputePipelineState(finds)
            overAtlas(encoder)
        }
        encoder.setComputePipelineState(steps)
        let one = MTLSize(width: 1, height: 1, depth: 1)
        encoder.dispatchThreadgroups(one, threadsPerThreadgroup: one)
    }

    /// A pocket as the last finished step left it, for the tests and stills.
    struct Pocket {
        /// In the flock's own space, and its radius in body radii.
        var middle: SIMD3<Float>
        var radius: Float
        var size: Float
        /// How strongly it is drawn in, blown and held hollow now.
        var force: SIMD3<Float>
        /// Seconds since it was lit, and since it blew, nil before.
        var age: Float
        var since: Float?
        var charge: Float
        var seed: Float
    }

    var pockets: [Pocket] {
        let lanes = chain.contents().bindMemory(
            to: SIMD4<Float>.self, capacity: 1 + Self.pocketLanes * Self.most)
        return (0..<Int(lanes[0].x)).compactMap { index in
            let at = 1 + Self.pocketLanes * index
            let (force, before, middle) = (lanes[at], lanes[at + 1], lanes[at + 2])
            guard middle.w > -2 else { return nil }
            return Pocket(
                middle: SIMD3(middle.x, middle.y, middle.z), radius: force.w,
                size: lanes[at + 3].w, force: SIMD3(force.x, force.y, force.z),
                age: lanes[at + 4].x, since: middle.w < 0 ? nil : middle.w,
                charge: lanes[at + 4].y, seed: before.w)
        }
    }

    /// The pockets lit and blown since the last chain began, for the tests and stills.
    var counts: (lit: Int, blown: Int) {
        let head = chain.contents().load(as: SIMD4<Float>.self)
        return (Int(head.z), Int(head.y))
    }

    /// The share of the flock's settling density a cell is spread to from, and at which it spreads
    /// as readily as it can.
    static let dense: ClosedRange<Float> = 0.35...1.6
    /// The density at which a pocket is half as charged as it can be.
    static let half: Float = 1.2
    /// How often a place takes, of a hundred, where the flock is as dense and as driven as can be.
    static let takes: Float = 12
    /// How much less readily each pocket lit in a chain leaves the next to take, and the seconds
    /// over which the flock gathers again from it.
    static let spends: Float = 0.3
    static let restSeconds: Float = 1.2
    /// How much more readily a front takes on a whole hit, and how far round it, in body radii.
    static let shakes: (more: Float, round: Float) = (3, 0.12)
    /// How fast a front drives the flock, in body radii a second, where it is driven whole.
    static let driven: Float = 0.8
    /// How far past a blast its front runs, in body radii, for the least and the largest, the
    /// seconds most of that takes, and how fast it creeps on after, in body radii a second.
    static let runsOn: (least: Float, more: Float) = (0.35, 0.75)
    static let creeps: Float = 0.3
    static let frontSeconds: Float = 0.3
    /// How readily a front takes a second way, against its first.
    static let branches: Float = 0.4
    /// The seconds from lit to blown with no drum, for a cool pocket and a hot one, the least, and
    /// how much longer one waits where drums are heard: under a beat for a hot one, or a steady kick
    /// would blow one each beat.
    static let fuse: (cool: Float, hot: Float) = (0.6, 0.08)
    static let leastGather: Float = 0.06
    static let waits: Float = 1.1
    /// The heat and density under which a pocket no drum blew goes out.
    static let goesOut: Float = 0.12
    /// How long a pocket takes to draw in whole, in seconds.
    static let gatherSeconds: Float = 0.2
    /// The pockets' radius in body radii as they gather, and a blast's by its weight.
    static let radii: ClosedRange<Float> = 0.25...0.36
    static let blastRadii: ClosedRange<Float> = 0.28...0.72
    /// How fast a blast's push falls by its weight, and how long its hollow holds and closes over,
    /// each times up to `longestHold` for the heaviest, in seconds.
    static let blastSeconds: ClosedRange<Float> = 0.1...0.19
    static let hollowSeconds: Float = 0.35
    static let closeSeconds: Float = 0.7
    static let longestHold: Float = 2.1

    static func mix(_ range: ClosedRange<Float>, _ by: String) -> String {
        "mix(float(\(range.lowerBound)), float(\(range.upperBound)), \(by))"
    }

    static let source = """
        struct Pocket {
            // How strongly it is drawn in, blown and held hollow, 0 to 1, and its radius in body
            // radii; the same in the step before, for a flock steered by halves, and its seed.
            float4 force;
            float4 before;
            // Its middle in the flock's own space, and the seconds since it blew: -1 lit, -2 none.
            float4 middle;
            // Which way the flock thins out round it, up to 1 long, and its blast's size.
            float4 lean;
            // Seconds since it was lit, its charge by how dense the flock was, its weight, 0 to 1, and which
            // of its front's ways have set another off: 1, 2 or both.
            float4 state;
        };
        struct Chain {
            // How many of the pockets may push, how many blew and were lit in this chain, and how much
            // of the flock they spent.
            float4 head;
            Pocket pockets[\(most)];
        };
        struct ChainAsked {
            // dt, the hit, the heat, the lever; whether it starts, spreads, runs, hears drums; the
            // force, the beat, the chain's seed; the way to the eye.
            float4 time;
            float4 how;
            float4 own;
            float4 eye;
        };

        // The middle of `cell` in the flock's own space.
        static float3 cellMiddle(int3 cell, constant FlockUniforms &u) {
            return ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
        }

        // How dense the flock is at `cell`, over it and the six beside it.
        static float nearDensity(int3 at, texture2d<float, access::read> atlas, int cells,
                                 int columns) {
            float near = densityIn(at, atlas, cells, columns);
            for (int axis = 0; axis < 3; axis++) {
                int3 way = int3(axis == 0, axis == 1, axis == 2);
                near += densityIn(at + way, atlas, cells, columns)
                    + densityIn(at - way, atlas, cells, columns);
            }
            return near / 7.0;
        }

        // How far out a blast's front is, in body radii.
        static float frontAt(float since, float radius, float size) {
            return 0.6 * radius + (\(runsOn.least) + \(runsOn.more) * size)
                * (1.0 - exp(-since / \(frontSeconds))) + \(creeps) * since;
        }

        kernel void findPocket(texture2d<float, access::read> atlas [[texture(\(atlasIndex))]],
                               constant FlockUniforms &u [[buffer(2)]],
                               const device Chain &chain [[buffer(\(index))]],
                               device atomic_uint *found [[buffer(\(foundIndex))]],
                               constant ChainAsked &asked [[buffer(\(askedIndex))]],
                               uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            float reach = max(u.reach.x, 1e-3);
            float3 middle = cellMiddle(cell, u);
            float3 off = (middle - canvasIn(u.thrown.xyz, u)) / reach;
            float out = length(off);
            if (out > 1.15) return;
            int3 at = int3(round(float3(cell) + u.gridShift.xyz));
            uint block = uint(cell.x / 5) + 13u * uint(cell.y / 5) + 169u * uint(cell.z / 5);
            float lot = random01(block * 7919u + uint(asked.own.z) * 104729u);
            float edge = 1.0 - smoothstep(0.75, 1.15, out);
            float eye = smoothstep(-0.3, 0.4, dot(off, asked.eye.xyz));
            uint number = uint(cell.x) + uint(cells) * (uint(cell.y) + uint(cells) * uint(cell.z));
            if (asked.how.x > 0.0) {
                float near = nearDensity(at, atlas, cells, columns) / max(u.hits.w, 1e-3);
                float far = 0.0;
                for (int axis = 0; axis < 3; axis++) {
                    int3 way = 5 * int3(axis == 0, axis == 1, axis == 2);
                    far += densityIn(at + way, atlas, cells, columns)
                        + densityIn(at - way, atlas, cells, columns);
                }
                far /= 6.0 * max(u.hits.w, 1e-3);
                if (near < 0.3) return;
                // The first is off the middle.
                float score = sqrt(min(near, 64.0)) * (0.5 + min(near / (far + 0.2), 3.0))
                    * (0.25 + 0.75 * lot) * edge * (0.45 + 0.55 * eye)
                    * (0.2 + 0.8 * smoothstep(0.2, 0.5, out));
                uint rank = uint(min(score * 256.0, 16383.0));
                if (rank > 0u) {
                    atomic_fetch_max_explicit(&found[\(2 * most)], (rank << 18) | number,
                                              memory_order_relaxed);
                }
                return;
            }
            // A drum shakes the next loose from a little round the front too.
            float half_ = u.grid.z / u.grid.x / reach + \(shakes.round) * asked.time.y;
            uint count = uint(chain.head.x);
            float near = -1.0;
            float3 moves = 0.0;
            for (uint index = 0u; index < count; index++) {
                float4 from = chain.pockets[index].middle;
                uint spent = uint(chain.pockets[index].state.w);
                if (from.w < 0.0 || spent == 3u) continue;
                float3 away = (middle - from.xyz) / reach;
                float far = length(away);
                float radius = chain.pockets[index].force.w;
                float size = chain.pockets[index].lean.w;
                if (far + half_ < frontAt(from.w, radius, size)
                    || far - half_ > frontAt(from.w + asked.time.x, radius, size)) continue;
                float3 way = away / max(far, 1e-4);
                uint seed = uint(chain.pockets[index].before.w);
                float3 split = float3(random01(seed * 3u + 1u), random01(seed * 3u + 2u),
                                      random01(seed * 3u + 3u)) - 0.5;
                uint side = dot(way, split) > 0.0 ? 1u : 0u;
                if ((spent & (side + 1u)) != 0u) continue;
                if (near < 0.0) {
                    near = nearDensity(at, atlas, cells, columns) / max(u.steer.z, 1e-3);
                    moves = velocityIn(at, atlas, cells, columns);
                }
                float dense = smoothstep(\(dense.lowerBound), \(dense.upperBound), near);
                float push = saturate(dot(moves, way) / (\(driven) * reach));
                float gain = dense * (0.35 + 0.65 * push);
                gain *= gain * asked.time.z * edge * (0.6 + 0.4 * eye)
                    * (spent > 0u ? \(branches) : 1.0) * \(takes / 100)
                    * (1.0 + \(shakes.more) * asked.time.y) / (1.0 + \(spends) * chain.head.w);
                for (uint other = 0u; other < count; other++) {
                    float4 there = chain.pockets[other].middle;
                    if (there.w < -1.5 || other == index) continue;
                    gain *= smoothstep(0.15, 0.4, length(middle - there.xyz) / reach);
                }
                // The place takes where its lot is under how readily the flock takes there.
                if (gain <= lot) continue;
                uint rank = uint(min(64.0 * gain / max(lot, 1e-4), 16383.0));
                atomic_fetch_max_explicit(&found[2u * index + side], (rank << 18) | number,
                                          memory_order_relaxed);
            }
        }

        // The pocket `found`, lit.
        static Pocket litPocket(uint found, uint seed, float charge,
                                texture2d<float, access::read> atlas, constant FlockUniforms &u) {
            uint cells = uint(u.grid.x);
            uint number = found & 0x3FFFFu;
            int3 cell = int3(uint3(number % cells, number / cells % cells,
                                   number / (cells * cells)));
            int3 at = int3(round(float3(cell) + u.gridShift.xyz));
            int columns = int(u.grid.y);
            float3 thins = 0.0;
            float sum = 0.0;
            for (int axis = 0; axis < 3; axis++) {
                int3 way = int3(axis == 0, axis == 1, axis == 2);
                for (int step = 2; step <= 6; step += 2) {
                    float ahead = densityIn(at + step * way, atlas, int(cells), columns);
                    float behind = densityIn(at - step * way, atlas, int(cells), columns);
                    thins += (behind - ahead) * float3(way);
                    sum += ahead + behind;
                }
            }
            float near = nearDensity(at, atlas, int(cells), columns) / max(u.steer.z, 1e-3);
            Pocket made;
            made.force = float4(0.0, 0.0, 0.0, \(mix(radii, "random01(seed + 5u)")));
            made.before = float4(0.0, 0.0, 0.0, float(seed));
            made.middle = float4(cellMiddle(cell, u), -1.0);
            float3 lean = 2.0 * thins / max(sum, 1e-3);
            made.lean = float4(lean / max(length(lean), 1.0), 0.0);
            made.state = float4(0.0, charge * near / (near + \(half)), 0.0, 0.0);
            return made;
        }

        static void blowPocket(device Pocket &pocket, float hit, float heat, float lever) {
            float charge = pocket.state.y;
            pocket.lean.w = lever * saturate(hit * (0.5 + 0.5 * charge) * (0.8 + 0.2 * heat));
            float weight = saturate(hit * charge * (0.65 + 0.35 * heat));
            pocket.state.z = weight;
            pocket.force.w = \(mix(blastRadii, "weight"));
            pocket.middle.w = 0.0;
        }

        kernel void stepChain(texture2d<float, access::read> atlas [[texture(\(atlasIndex))]],
                              constant FlockUniforms &u [[buffer(2)]],
                              device Chain &chain [[buffer(\(index))]],
                              device uint *found [[buffer(\(foundIndex))]],
                              constant ChainAsked &asked [[buffer(\(askedIndex))]]) {
            float dt = asked.time.x;
            chain.head.w *= exp(-dt / \(restSeconds));
            float hit = asked.time.y;
            float heat = asked.time.z;
            float lever = asked.time.w;
            uint seed = uint(asked.own.z);
            if (asked.how.x > 0.0) {
                for (uint index = 0u; index < \(most)u; index++) {
                    chain.pockets[index].middle.w = -2.0;
                }
                chain.head = 0.0;
                uint first = found[\(2 * most)];
                if (first != 0u) {
                    Pocket made = litPocket(first, (seed * 31u + 7u) & 4095u, 1.0, atlas, u);
                    // On the hit itself, and nothing before it.
                    made.state.y = 1.0;
                    chain.pockets[0] = made;
                    blowPocket(chain.pockets[0], hit, heat, lever);
                    chain.head = float4(1.0, 1.0, 1.0, 1.0);
                }
            } else {
                for (uint index = 0u; index < \(most)u; index++) {
                    device Pocket &pocket = chain.pockets[index];
                    float since = pocket.middle.w;
                    if (since < -1.5) continue;
                    pocket.before.xyz = pocket.force.xyz;
                    pocket.state.x += dt;
                    if (since >= 0.0) {
                        pocket.middle.w = since + dt;
                        continue;
                    }
                    float charge = pocket.state.y;
                    float own = random01(uint(pocket.before.w) + 11u);
                    float fuse = mix(\(fuse.cool), \(fuse.hot), charge) * (0.7 + 0.6 * own)
                        * (asked.how.w > 0.0 ? \(waits) : 1.0);
                    if (asked.how.z <= 0.0) continue;
                    if (hit > 0.0 && pocket.state.x >= \(leastGather)) {
                        blowPocket(pocket, hit, heat, lever);
                    } else if (pocket.state.x >= fuse) {
                        if (charge * heat < \(goesOut)) {
                            pocket.state.x = -1.0;
                            pocket.middle.w = -1.2;
                            continue;
                        }
                        blowPocket(pocket, asked.own.x * (0.65 + 0.35 * charge), heat, lever);
                    } else {
                        continue;
                    }
                    chain.head.y += 1.0;
                }
            }
            // What the fronts set off. What is lit now has its place found in this step's flock.
            for (uint way = 0u; way < \(2 * most)u; way++) {
                uint cell = found[way];
                found[way] = 0u;
                if (cell == 0u || asked.how.y <= 0.0 || asked.how.x > 0.0) continue;
                uint free = 0u;
                while (free < \(most)u && chain.pockets[free].middle.w > -1.5) free++;
                if (free == \(most)u) continue;
                device Pocket &from = chain.pockets[way / 2u];
                if (from.middle.w < 0.0) continue;
                // The next has less, the less the last was. Two fronts, or a front's two ways, may have found one place.
                Pocket made = litPocket(cell, (seed * 31u + uint(chain.head.z) * 977u + 977u)
                                              & 4095u, 0.75 + 0.25 * from.state.z, atlas, u);
                bool isNew = true;
                for (uint index = 0u; index < \(most)u; index++) {
                    float4 there = chain.pockets[index].middle;
                    if (there.w > -1.5 && there.w < 0.0
                        && length(there.xyz - made.middle.xyz) < 0.3 * max(u.reach.x, 1e-3)) {
                        isNew = false;
                    }
                }
                if (!isNew) continue;
                chain.head.zw += 1.0;
                chain.pockets[free] = made;
                from.state.w += float(way % 2u + 1u);
            }
            found[\(2 * most)] = 0u;
            float last = 0.0;
            for (uint index = 0u; index < \(most)u; index++) {
                device Pocket &pocket = chain.pockets[index];
                float since = pocket.middle.w;
                if (since < -1.5) continue;
                float3 force = 0.0;
                if (since < 0.0) {
                    bool goes = asked.how.z > 0.0 && since > -1.1;
                    force.x = goes
                        ? lever * smoothstep(0.0, \(gatherSeconds), pocket.state.x)
                        : max(pocket.before.x - dt / \(gatherSeconds), 0.0);
                    if (!goes && force.x <= 0.0 && pocket.before.x <= 0.0) since = -2.0;
                } else {
                    float weight = pocket.state.z;
                    float size = pocket.lean.w;
                    float blast = exp(-since / \(mix(blastSeconds, "weight")));
                    float holds = 1.0 + \(longestHold - 1) * weight;
                    float closes = smoothstep(\(hollowSeconds) * holds,
                                              \(hollowSeconds + closeSeconds) * holds, since);
                    force.y = blast > 0.01 ? size * blast : 0.0;
                    force.z = size * smoothstep(0.0, 0.08, since) * (1.0 - closes);
                    if (closes >= 1.0 && pocket.before.z <= 0.0) since = -2.0;
                }
                pocket.force.xyz = force;
                pocket.middle.w = since;
                if (since > -1.5) last = float(index + 1u);
            }
            chain.head.x = last;
        }

        """
}

/// The chain's push in Metal (ADR 0540): a pass after the steer that draws each pocket's
/// particles in toward it, then throws them out of it, each by its own strength and as far as a
/// noise of its side of the pocket and the flock's thinning out there let it, so the front is
/// ragged and a few fly out as shreds, and then holds the hollow open while it closes slowly under
/// the flock's own forces. What a blast throws presses on what is next to it. It moves no
/// particle outside its pockets, and runs only while one may still push.
enum DetonationShaders {
    /// How fast a pocket draws in and its blast throws, at the most common strength, in pocket
    /// radii a second, and how fast a particle takes each, and the hollow's push, a second.
    static let gatherPace: Float = 6.5
    static let blastPace: Float = 11
    static let hollowPace: Float = 1.6
    static let gatherGrip: Float = 26
    static let blastGrip: Float = 40
    static let hollowGrip: Float = 7
    /// The share of the pocket's particles that are shreds, thrown this many times as fast.
    static let shreds: Float = 0.12
    static let shredPace: Float = 2.1
    /// How much faster the largest blast throws, and how much further out of the body, in body radii.
    static let harder: Float = 0.6
    static let further: Float = 0.3
    /// How much further a blast goes to where the flock thins out, and less to where it doesn't.
    static let vents: Float = 0.6

    static let source = """
        \(DensePockets.source)
        // A step of the chain's forces on particle `identity`, at the place the steer moved it to.
        // For a part of the flock, steered over a few steps, each force is between the last two's.
        static void detonated(thread float3 &place, thread float3 &v, uint identity,
                              constant FlockUniforms &u, const device Chain &chain) {
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            float earlier = u.dense.z / dt;
            float3 change = float3(0.0);
            // How far out each may be thrown: a blast on the body's edge would else pile what
            // it throws on the bound, whose edge then shows as an arc.
            float3 off = canvasIn(place, u) - canvasIn(u.thrown.xyz, u);
            float limit = 0.75 + 0.6 * random01(identity * 13u + 5u);
            float outside = length(off) / max(u.reach.x, 1e-3) - limit;
            uint count = uint(chain.head.x);
            for (uint index = 0u; index < count; index++) {
                float4 middle = chain.pockets[index].middle;
                if (middle.w < -1.5) continue;
                float4 now = chain.pockets[index].force;
                float4 before = chain.pockets[index].before;
                float3 force = mix(now.xyz, before.xyz, earlier);
                float radius = now.w * max(u.reach.x, 1e-3);
                float3 away = place - canvasOut(middle.xyz, u);
                float far = length(away) / radius;
                if (far > 3.0) continue;
                float4 lean = chain.pockets[index].lean;
                float3 out = away / max(far * radius, 1e-4);
                uint key = identity * 31u + uint(before.w) * 7919u;
                float own = random01(key);
                float turns = random01(key + 1u);
                // How far this side of the pocket reaches: further to where the flock thins out,
                // with broad lobes, and tongues on them.
                float phase = before.w * 0.37;
                float side = clamp((1.0 + \(vents) * dot(out, lean.xyz))
                                       * (1.0 + 0.5 * organicWave(1.9 * out, 0.0, phase)
                                          + 0.35 * organicWave(5.7 * out, 1.0, phase + 3.0)),
                                   0.25, 2.3);
                float reached = far / side;
                float along = dot(v + change, out);
                if (force.x > 0.0) {
                    float pull = smoothstep(0.15 + 0.3 * turns, 0.5 + 0.4 * turns, far)
                        * (1.0 - smoothstep(1.4, 2.3, reached));
                    float take = force.x * pull * (1.0 - exp(-\(gatherGrip) * dt));
                    float pace = -\(gatherPace) * radius * (0.3 + 1.1 * own);
                    change += take * min(pace - along, 0.0) * out;
                }
                if (force.y > 0.0) {
                    // The smaller, the softer its front.
                    float inside = 1.0 - smoothstep(0.45 + 0.4 * lean.w, 1.7, reached);
                    float room = 1.0 - smoothstep(-0.2, 0.2, outside - \(further) * lean.w);
                    float3 bent = organicWave3(2.4 * away / radius + phase, 0.0);
                    float3 way = normalize(out + 0.5 * bent + 1e-4);
                    float pace = \(blastPace) * (1.0 + \(harder) * lean.w) * room * radius * side * (0.25 + 1.3 * own * own)
                        * (turns < \(shreds) ? \(shredPace) : 1.0);
                    float take = force.y * inside * (1.0 - exp(-\(blastGrip) * dt));
                    change += take * max(pace - dot(v + change, way), 0.0) * way;
                }
                if (force.z > 0.0 && own > 0.1) {
                    float inside = 1.0 - smoothstep(0.7, 1.15, reached);
                    float take = force.z * inside * (1.0 - exp(-\(hollowGrip) * dt));
                    change += take * max(\(hollowPace) * radius * (0.4 + own) - along, 0.0) * out;
                }
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

extension FlockRenderer {
    /// The chain of detonations now: the director's, or by hand with it off.
    var detonation: Detonation.Frame { direction?.detonation ?? director.detonation.frame }
}
