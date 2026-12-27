import Choreography
import Metal
import simd

/// Where a new form takes up the flock (`FormSpread`, ADR 0639), on a grid round the body: how ready
/// each place is for it, against the rest. The director says how much of the flock has the form, and the
/// readiest places that hold that much of it are the ones that do, whatever the field is.
///
/// **What makes a place ready.** A hit that speeds it up more than it does the rest of the body, by how
/// much, or a flock parting from the body there (`TemperField`). Each place is also nearly as ready as
/// the readiest beside it, less a cost of its own, so the form is handed on from place to place: the
/// cost is uneven, less where the flock is crowded and along the looks' strands, so the border of what has
/// the form is uneven too. With no hits it starts where a noise of the track's is least.
///
/// **What has the form keeps it.** Those places draw level with the readiest, so a hit elsewhere starts
/// another without taking theirs, and where the share falls the last to take the form give it back.
///
/// **It goes where the flock goes.** What a place knows moves with the particles that are in it: left
/// where it lay, a turning body carried its new form out of the place, which gave it to whatever came by.
///
/// The steer reads the order from a texture (`argument`), in a kernel with `SteerIdle.spread`'s code. At
/// Spreading Form 0, and with no mingle running, nothing runs and nothing is made.
final class FormSpreadField {
    /// The order's texture in the steer's kernels, past every other's on its encoder.
    static let textureIndex = 28
    /// The grid's cells a side, and its half width in body radii.
    static let side = 24
    static let halfWidth: Float = 1.5
    /// A cell's words: its votes, those as numbers its neighbors read, and what it knows, twice. After
    /// the cells come the body's sums, its usual speed and the highest readiness, now and as this step's
    /// order counts from it; the votes for each of the readiness's bins, which are so many to what a
    /// usual cell costs; and the order at their edges.
    static let words = 20
    static let bins = 512
    static let binsPerStep: Float = 8
    static let (counts, orders) = (6, 6 + bins)
    static let totals = orders + bins + 1
    /// The seconds a cell keeps what was added, those its usual speed follows over, and those a place
    /// takes to come to its place in the order.
    static let memory: Float = 0.1
    static let usual: Float = 0.6
    static let easeSeconds: Float = 0.3
    /// And those it counts for before anything makes a place ready: until then its votes are too few.
    static let settles: Float = 0.25
    /// And those a place that has the form draws level with the readiest over.
    static let keeps: Float = 1
    /// How ready a hit that doubles a place's speed against the body's makes it in a second, in what a
    /// usual cell costs, and a flock that parts from all of it.
    static let gives: Float = 400
    static let parts: Float = 20
    /// How sharply the places that have the form part from those that don't.
    static let sharp: Float = 10

    private let device: MTLDevice
    private var cells: MTLBuffer?
    private(set) var order: MTLTexture?
    private var step = 0
    /// The change of look it runs for.
    private var change: Int?
    /// The seconds it has run for that.
    private var elapsed: Float = 0

    init(device: MTLDevice) { self.device = device }

    /// The texture as the steer's kernels take it.
    static let argument = """
        texture3d<float, access::sample> spreadOrder [[texture(\(textureIndex)), function_constant(steerSpread)]],
        """

    /// Whether it holds the order for the change `patch` is of.
    fileprivate func holds(_ patch: LookMingle.Patch) -> Bool { change == patch.change }

    /// No mingle runs by it: the next starts it from nothing.
    fileprivate func rest() { change = nil }

    fileprivate func make() -> Bool {
        if cells == nil {
            let count = Self.side * Self.side * Self.side
            cells = device.makeBuffer(
                length: 4 * (count * Self.words + Self.totals), options: .storageModePrivate)
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type3D
            descriptor.pixelFormat = .r16Float
            (descriptor.width, descriptor.height, descriptor.depth) = (
                Self.side, Self.side, Self.side
            )
            descriptor.storageMode = .private
            descriptor.usage = [.shaderRead, .shaderWrite]
            order = device.makeTexture(descriptor: descriptor)
        }
        return cells != nil && order != nil
    }

    /// One step of the grid by `seconds` for the change `patch` is of, over the flock's `particles`, or
    /// none with nil: the order stays as it is. False with no order for that change.
    fileprivate func encode(
        on commands: MTLCommandBuffer, _ pipelines: FlockOptionalPipelines,
        _ patch: LookMingle.Patch, _ uniforms: inout FlockUniforms,
        particles: (positions: MTLBuffer, velocities: MTLBuffer, identities: MTLBuffer),
        tempers: MTLBuffer?, asTheyLie: Bool, seconds dt: Float?
    ) -> Bool {
        guard make(), let cells, let vote = pipelines[.spreadVote],
            let steps = Self.passes.reduce(
                [],
                { made, kernel in
                    made.flatMap { made in pipelines[kernel].map { made + [$0] } }
                })
        else { return false }
        let isNew = !holds(patch)
        guard let dt else { return !isNew }
        if isNew {
            guard let blit = commands.makeBlitCommandEncoder() else { return false }
            blit.fill(buffer: cells, range: 0..<cells.length, value: 0)
            blit.endEncoding()
        }
        guard let encoder = commands.makeComputeCommandEncoder() else { return false }
        defer { encoder.endEncoding() }
        (change, step, elapsed) = (patch.change, step + 1, isNew ? 0 : elapsed + dt)
        let settled = elapsed > Self.settles
        encoder.setBuffer(particles.positions, offset: 0, index: 0)
        encoder.setBuffer(particles.velocities, offset: 0, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.setLanes(
            [
                SIMD4(isNew ? 1 : 0, settled ? patch.spread : 0, dt, tempers == nil ? 0 : 1),
                // The next two as `pigmentTurns` reads them.
                SIMD4(Float(step % PigmentField.turns), Float(step % 2), 0, 0),
                SIMD4(
                    exp(-dt / Self.memory), settled ? 1 - exp(-dt / Self.usual) : 1,
                    1 - exp(-dt / Self.easeSeconds), 1 - exp(-dt / Self.keeps)),
                SIMD4(Float(patch.change % 4096), asTheyLie ? 1 : 0, 0, 0),
                SIMD4(patch.drift, patch.scale),
            ], index: 3)
        encoder.setBuffer(cells, offset: 0, index: 4)
        encoder.setBuffer(tempers ?? particles.identities, offset: 0, index: 5)
        encoder.setBuffer(particles.identities, offset: 0, index: ParticleSort.identitiesIndex)
        encoder.setTexture(order, index: 0)
        let group = MTLSize(width: 64, height: 1, depth: 1)
        let share = asTheyLie ? PigmentField.turns * group.width : group.width
        encoder.setComputePipelineState(vote)
        encoder.dispatchThreadgroups(
            MTLSize(width: Int(uniforms.grid.w) / share + 1, height: 1, depth: 1),
            threadsPerThreadgroup: group)
        let blocks = MTLSize(width: Self.side / 4, height: Self.side / 4, depth: Self.side / 4)
        let one = MTLSize(width: 1, height: 1, depth: 1)
        for (kernel, step) in zip(Self.passes, steps) {
            encoder.setComputePipelineState(step)
            encoder.dispatchThreadgroups(
                kernel == .spreadRank ? one : blocks,
                threadsPerThreadgroup: kernel == .spreadRank
                    ? one : MTLSize(width: 4, height: 4, depth: 4))
        }
        return true
    }

    /// What runs over the cells after the votes, in order.
    private static let passes: [FlockOptionalKernel] = [
        .spreadGather, .spreadHand, .spreadRank, .spreadOrder,
    ]
}

extension FlockRenderer {
    /// Steps the grid a mingle spreads by, after the density's; without it the share goes by the
    /// patches' noise.
    func encodeFormSpread(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        guard let mingle = direction?.mingle, mingle.isActive, mingle.patch.spread > 0 else {
            return swarmGrid.formSpread.rest()
        }
        let tempered = direction?.tempers.weight ?? 0 > 0
        let asTheyLie = particleCount >= halfSteer.least && !halfSteer.isOff
        // A step of zero redraws a still flock, and a new change starts at once.
        let dt = uniforms.motion.x
        let seconds =
            dt > 0
            ? swarmGrid.handingTurns.seconds(
                .spread, dt, inParts: asTheyLie && swarmGrid.formSpread.holds(mingle.patch)) : nil
        pass("form spread", commands) { commands in
            guard
                swarmGrid.formSpread.encode(
                    on: commands, pipelines.optional, mingle.patch, &uniforms,
                    particles: (positions, velocities, identities),
                    tempers: tempered ? sorter.marks[.temper] : nil,
                    asTheyLie: asTheyLie, seconds: seconds)
            else { return }
            uniforms.minglePatch.1.w = mingle.patch.spread
        }
    }
}

/// The spread in Metal (`FormSpreadField`).
enum FormSpreadShaders {
    /// What the steer reads, beside the mingle's own code.
    static let share = """
        // With `FormSpreadField`'s order in the kernel (ADR 0639), in place of the patches' noise.
        constant bool steerSpread [[function_constant(\(index))]];
        constexpr sampler spreadSampler(filter::linear, address::clamp_to_edge);

        // The mingle's share where particle `p` is: whole in the places that come first in the order,
        // exact at 0 and 1.
        static float spreadShareAt(float3 p, texture3d<float, access::sample> spreadOrder,
                                   constant FlockUniforms &u) {
            float3 at = 0.5 + canvasIn(p, u) / (\(2 * FormSpreadField.halfWidth) * u.reach.x);
            float order = spreadOrder.sample(spreadSampler, at).x;
            return saturate(u.mingle.x * \(1 + FormSpreadField.sharp) - \(FormSpreadField.sharp) * order);
        }

        """
    /// Its constant, among the steer's.
    static let index =
        FlockPipelines.steerIdleIndex + SteerIdle.groups.firstIndex(of: .spread)!

    static let source = """
        constant int spreadSide = \(FormSpreadField.side);
        constant uint spreadWords = \(FormSpreadField.words)u;
        constant uint spreadAll = \(FormSpreadField.words * FormSpreadField.side * FormSpreadField.side * FormSpreadField.side)u;
        constant uint spreadCounts = \(FormSpreadField.counts)u;
        constant uint spreadOrders = \(FormSpreadField.orders)u;
        constant uint spreadBins = \(FormSpreadField.bins)u;

        static uint spreadPlace(int3 cell) {
            return spreadWords * uint(cell.x + spreadSide * (cell.y + spreadSide * cell.z));
        }

        // Where in a cell's words what it knows begins, as the last step left it or this one leaves it: how
        // ready it is, its place in the order, and its usual speed and share of flocks.
        static uint spreadState(constant float4 *lanes, bool last) {
            uint odd = uint(lanes[1].y) & 1u;
            return 12u + 4u * (last ? odd : 1u - odd);
        }

        // That at the grid's place `at`, between the cells round it.
        static float4 spreadHeld(float3 at, uint state, const device float *cells) {
            at = clamp(at, 0.0, float(spreadSide) - 1.0);
            int3 low = min(int3(at), spreadSide - 2);
            float3 over = at - float3(low);
            float4 held = 0.0;
            for (int corner = 0; corner < 8; corner++) {
                int3 off = int3(corner & 1, corner >> 1 & 1, corner >> 2);
                float3 part = mix(1.0 - over, over, float3(off));
                uint there = spreadPlace(low + off) + state;
                held += part.x * part.y * part.z
                    * float4(cells[there], cells[there + 1u], cells[there + 2u], cells[there + 3u]);
            }
            return held;
        }

        // A sixteenth of the flock, each in its cell: the body's number and their speed over the flock's
        // pace and way, and the number with a temper of their own.
        kernel void spreadVote(const device float4 *positions [[buffer(0)]],
                               const device float4 *velocities [[buffer(1)]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *lanes [[buffer(3)]],
                               device atomic_int *cells [[buffer(4)]],
                               const device uint *tempers [[buffer(5)]],
                               const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                               uint index [[thread_position_in_grid]]) {
            uint id = index;
            if (!pigmentTurns(id, identities, u, lanes)) return;
            uint identity = identities[id];
            float3 p = positions[id].xyz;
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            if (u.world.x > 0.0 && worldFar(identity, p, u)) return;
            int3 cell = int3(floor((0.5 + canvasIn(p, u)
                                    / (\(2 * FormSpreadField.halfWidth) * u.reach.x)) * float(spreadSide)));
            if (any(cell < 0) || any(cell >= spreadSide)) return;
            uint at = spreadPlace(cell);
            if (lanes[0].w > 0.0 && (tempers[id] & temperBits) != 0u) {
                atomic_fetch_add_explicit(&cells[at + 2u], 64, memory_order_relaxed);
                return;
            }
            float pace = max(u.motion.y * (u.limits.y > 0.5 ? u.softSpeed.y : 1.0), 1e-3);
            int speed = int(rint(64.0 * min(length(velocities[id].xyz) / pace, 8.0)));
            atomic_fetch_add_explicit(&cells[at], 64, memory_order_relaxed);
            atomic_fetch_add_explicit(&cells[at + 1u], speed, memory_order_relaxed);
            float3 way = clamp(canvasIn(velocities[id].xyz, u), -8.0, 8.0);
            for (uint axis = 0; axis < 3u; axis++) {
                atomic_fetch_add_explicit(&cells[at + 3u + axis], int(rint(64.0 * way[axis])),
                                          memory_order_relaxed);
            }
        }

        // What a cell holds now, as numbers its neighbors may read, and what is kept of its votes.
        kernel void spreadGather(constant float4 *lanes [[buffer(3)]],
                                 device int *cells [[buffer(4)]],
                                 uint3 place [[thread_position_in_grid]]) {
            uint at = spreadPlace(int3(place));
            int2 sums = int2(cells[at], cells[at + 1u]);
            for (uint word = 0; word < 6u; word++) {
                float held = float(cells[at + word]);
                cells[at + 6u + word] = as_type<int>(held / 64.0);
                cells[at + word] = int(held * lanes[2].x);
            }
            if (sums.x == 0) return;
            device atomic_int *all = reinterpret_cast<device atomic_int *>(cells) + spreadAll;
            atomic_fetch_add_explicit(&all[0], sums.x / 16, memory_order_relaxed);
            atomic_fetch_add_explicit(&all[1], sums.y / 16, memory_order_relaxed);
        }

        // How ready the cell is, from the hits, the flocks that part and the cells round it.
        kernel void spreadHand(constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *lanes [[buffer(3)]],
                               device float *cells [[buffer(4)]],
                               uint3 place [[thread_position_in_grid]]) {
            int3 cell = int3(place);
            uint at = spreadPlace(cell);
            uint was = spreadState(lanes, true);
            uint next = at + spreadState(lanes, false);
            float3 center = ((float3(cell) + 0.5) / float(spreadSide) - 0.5)
                * \(2 * FormSpreadField.halfWidth) * u.reach.x;
            float noise = partNoise(strandPlace(canvasOut(center, u), u) * 1.6 * lanes[4].w
                                        + lanes[4].xyz, \(MinglePatchShaders.seed)u);
            noise = saturate(0.5 + \(MinglePatchShaders.stretch) * (noise - 0.5));
            // The body's particles a cell of it holds on average, and its speed.
            float2 all = float2(as_type<int>(cells[spreadAll]), as_type<int>(cells[spreadAll + 1u])) / 4.0;
            float even = all.x * \(evenShare);
            float3 near = 2.0 * float3(cells[at + 6u], cells[at + 7u], cells[at + 8u]);
            float3 way = 2.0 * float3(cells[at + 9u], cells[at + 10u], cells[at + 11u]);
            float best = -1e9;
            for (int z = -1; z <= 1; z++) {
                for (int y = -1; y <= 1; y++) {
                    for (int x = -1; x <= 1; x++) {
                        int3 beside = cell + int3(x, y, z);
                        int away = abs(x) + abs(y) + abs(z);
                        if (away == 0 || any(beside < 0) || any(beside >= spreadSide)) continue;
                        uint there = spreadPlace(beside);
                        if (away == 1) {
                            near += float3(cells[there + 6u], cells[there + 7u], cells[there + 8u]);
                            way += float3(cells[there + 9u], cells[there + 10u], cells[there + 11u]);
                        }
                        best = max(best, cells[there + was]
                                   - (away == 1 ? 1.0 : away == 2 ? 1.414 : 1.732)
                                       * (0.35 + 1.55 * noise));
                    }
                }
            }
            float crowd = smoothstep(\(MinglePatchShaders.crowds.lowerBound), \(MinglePatchShaders.crowds.upperBound), near.x / max(8.0 * even, 1e-3));
            float speed = near.y / max(near.x, 1e-3);
            float parted = near.z / max(near.x + near.z, 1e-3);
            // What it knows comes from where its particles were: how ready, its place in the order, and
            // its usual speed and share of flocks.
            float3 from = float3(cell) - way / max(near.x, 1e-3) * lanes[0].z * float(spreadSide)
                / (\(2 * FormSpreadField.halfWidth) * u.reach.x);
            float4 held = spreadHeld(from, was, cells);
            float ready = held.x;
            if (lanes[0].x > 0.0) {
                ready = 2.5 * (1.0 - noise) + crowd;
                held.zw = float2(speed, parted);
            } else {
                // Few votes tell little.
                float sure = near.x / (near.x + 24.0);
                float whole = all.y / max(all.x, 1e-3) / max(cells[spreadAll + 2u], 1e-3);
                float rise = speed / max(held.z, 0.05) / max(whole, 0.05) - 1.0;
                float taken = saturate(u.mingle.x * \(1 + FormSpreadField.sharp)
                                       - \(FormSpreadField.sharp) * held.y);
                float given = \(FormSpreadField.gives) * clamp(rise - 0.06, 0.0, 0.6)
                    + \(FormSpreadField.parts) * max(parted - held.w - 0.02, 0.0);
                ready += lanes[0].y * lanes[0].z * sure * given * (1.0 - taken);
                ready = max(ready, best - 0.5 * (1.0 - crowd));
                ready = mix(ready, max(ready, cells[spreadAll + 4u]), taken * lanes[2].w);
                held.zw = mix(held.zw, float2(speed, parted), lanes[2].y);
            }
            cells[next] = ready;
            cells[next + 1u] = held.y;
            cells[next + 2u] = held.z;
            cells[next + 3u] = held.w;
            int mass = as_type<int>(cells[at]);
            if (mass <= 0) return;
            device atomic_int *sums = reinterpret_cast<device atomic_int *>(cells) + spreadAll;
            atomic_fetch_max_explicit(&sums[3], int(ready * 256.0), memory_order_relaxed);
            float highest = lanes[0].x > 0.0 ? 3.5 : cells[spreadAll + 4u];
            float under = (highest - ready) * \(FormSpreadField.binsPerStep);
            uint bin = uint(clamp(under, 0.0, float(spreadBins - 1u)));
            atomic_fetch_add_explicit(&sums[spreadCounts + bin], mass, memory_order_relaxed);
        }

        // How much of the body is in places readier than each bin, and what the next step starts from.
        kernel void spreadRank(constant float4 *lanes [[buffer(3)]],
                               device float *cells [[buffer(4)]],
                               uint thread_index [[thread_position_in_grid]]) {
            if (thread_index != 0u) return;
            device float *all = cells + spreadAll;
            float whole = 0.0;
            for (uint bin = 0; bin < spreadBins; bin++) {
                all[spreadOrders + bin] = whole;
                whole += float(as_type<int>(all[spreadCounts + bin]));
                all[spreadCounts + bin] = as_type<float>(0);
            }
            all[spreadOrders + spreadBins] = whole;
            for (uint bin = 0; bin <= spreadBins; bin++) all[spreadOrders + bin] /= max(whole, 1.0);
            float speed = float(as_type<int>(all[1])) / max(float(as_type<int>(all[0])), 1.0);
            all[2] = lanes[0].x > 0.0 ? speed : mix(all[2], speed, lanes[2].y);
            all[5] = lanes[0].x > 0.0 ? 3.5 : all[4];
            all[4] = float(as_type<int>(all[3])) / 256.0;
            all[3] = as_type<float>(0);
            all[0] = as_type<float>(0);
            all[1] = as_type<float>(0);
        }

        // Each cell's place in the order, by how ready it is.
        kernel void spreadOrder(constant float4 *lanes [[buffer(3)]],
                                device float *cells [[buffer(4)]],
                                texture3d<float, access::write> order [[texture(0)]],
                                uint3 place [[thread_position_in_grid]]) {
            uint at = spreadPlace(int3(place)) + spreadState(lanes, false);
            float ready = cells[at];
            const device float *all = cells + spreadAll;
            float under = clamp((all[5] - ready) * \(FormSpreadField.binsPerStep), 0.0,
                                float(spreadBins) - 0.001);
            uint bin = uint(under);
            float now = mix(all[spreadOrders + bin], all[spreadOrders + bin + 1u], under - float(bin));
            float shown = lanes[0].x > 0.0 ? now : mix(cells[at + 1u], now, lanes[2].z);
            cells[at + 1u] = shown;
            order.write(float4(shown), place);
        }

        """
    /// The share of a body spread evenly through its sphere that a cell holds.
    private static let evenShare =
        pow(2 * FormSpreadField.halfWidth / Float(FormSpreadField.side), 3) / (4 / 3 * Float.pi)
}
