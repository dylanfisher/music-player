import Metal

/// The splat in compute (ADR 0251): each particle of the sample adds its velocity times its
/// weight and its weight, and while the species are on their one-hot weights, to its cell as
/// whole numbers of 1/`scale`, which add up the same in any order. Then the sums are written to
/// the atlas, and to the species' atlas. So the particles splat as they lie, sorted by cell or
/// not, where points blended in half floats had to go in identity order to sum the same, and a
/// SIMD group's particles in the same cell add up before their one atomic.
final class GridSplat {
    /// What a sum's whole numbers are worth: 1/16384, finer than a half float's step past a
    /// weight of 1/8, and room for 131,072, twice a half float's largest.
    static let scale: Float = 16384
    /// The sums' planes: each cell's momentum and density, then its species' three and their
    /// weight, four values a cell each. Apart, a dense cell's momentum and its species take
    /// their atomics on cache lines of their own.
    static let planes = 2
    /// What the density grid's shift adds a step: the three-dimensional golden ratio's powers,
    /// whose fractions cover the cell evenly in any run of steps. Held still, the grid holds a
    /// dense slow crowd in a lattice of knots on its cells, since a particle's count moves to
    /// the next cell only at a face and its separation sees nothing finer (ADR 0277).
    static let shiftStep = SIMD4<Float>(0.819_172_5, 0.671_043_6, 0.549_700_5, 0)

    /// The whole cells added to a turn's shift before it is shared among its steps: they move a
    /// block nowhere in its cell, and spread the steps of a turn over it.
    static let shiftTurns = SIMD4<Float>(2, 1, 3, 0)

    /// The grid's next shift after `shift`, in cells, for a flock stepped in `parts`
    /// (`HalfSteer`): each of them sees every `parts`th shift, so those are `shiftStep` apart.
    static func shifted(_ shift: SIMD4<Float>, parts: Int = 1) -> SIMD4<Float> {
        var next =
            shift + (parts > 1 ? (shiftStep + shiftTurns) / Float(parts) : shiftStep)
        next -= next.rounded(.down)
        return next
    }

    /// The splat's two compute pipelines, cached per device in `FlockPipelines`. Metal compute
    /// pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let add: MTLComputePipelineState
        let write: MTLComputePipelineState
        let mend: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            add = try device.makeComputePipelineState(
                function: FlockRenderer.function("splatAdd", in: library))
            write = try device.makeComputePipelineState(
                function: FlockRenderer.function("splatWrite", in: library))
            mend = try device.makeComputePipelineState(
                function: FlockRenderer.function("mendParticles", in: library))
        }
    }

    private var pipelines: Pipelines
    /// Each atlas pixel's sums, in `planes`.
    private let sums: MTLBuffer
    /// What the splat finds lost, and the pass that brings it back.
    let finite: FiniteFlock

    func use(_ pipelines: Pipelines) { self.pipelines = pipelines }

    init(device: MTLDevice, pipelines: Pipelines) throws {
        self.pipelines = pipelines
        guard
            let sums = device.makeBuffer(
                length: Self.planes * ParticleSort.cells * 4 * MemoryLayout<Int32>.size,
                options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the splat's sums.") }
        self.sums = sums
        finite = try FiniteFlock(device: device, pipeline: pipelines.mend)
    }

    /// Encodes the splat of the first `drawn` identities of the particles, by `uniforms`, into
    /// `atlas`, and with `species` their weights into it, on `commands`, with `sort` binding
    /// the sort the splat makes on its way (`ParticleSort.bindSplat`), of `moved` particles, all
    /// the buffers hold, or nil where it sorts none. With `sample`, it reads the splat's sample
    /// there, as `CarriedFlock` laid it out. Gives whether it was encoded.
    @discardableResult
    func encode(
        positions: MTLBuffer, velocities: MTLBuffer, identities: MTLBuffer, drawn: Int,
        moved: Int?, sample: (buffer: MTLBuffer, behind: CarriedFlock.Behind?)? = nil,
        uniforms: inout FlockUniforms, atlas: MTLTexture,
        species: MTLTexture?,
        sort: (MTLComputeCommandEncoder) -> Void, on commands: MTLCommandBuffer
    ) -> Bool {
        guard let blit = commands.makeBlitCommandEncoder() else { return false }
        blit.fill(buffer: sums, range: 0..<sums.length, value: 0)
        finite.clear(blit)
        blit.endEncoding()
        guard let encoder = commands.makeComputeCommandEncoder() else { return false }
        sort(encoder)
        var kinds: UInt32 = (species == nil ? 0 : 1) + (sample == nil ? 0 : 2)
        encoder.setBuffer(positions, offset: 0, index: 0)
        encoder.setBuffer(velocities, offset: 0, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.setBytes(&kinds, length: MemoryLayout<UInt32>.size, index: 3)
        encoder.setBuffer(identities, offset: 0, index: 4)
        encoder.setBuffer(sums, offset: 0, index: 5)
        encoder.setBuffer(sample?.buffer ?? sums, offset: 0, index: CarriedFlock.splatIndex)
        var behind = CarriedFlock.Behind.lanes(sample?.behind)
        encoder.setBytes(
            &behind, length: MemoryLayout<SIMD2<Float>>.size,
            index: CarriedFlock.behindIndex.splat)
        encoder.setBuffer(finite.lost, offset: 0, index: FiniteFlock.index)
        encoder.setTexture(atlas, index: 0)
        encoder.setTexture(species ?? atlas, index: 1)
        let stride = max(Int(uniforms.tone.w), 1)
        let threads = max(moved ?? 0, (drawn + stride - 1) / stride)
        let width = min(256, pipelines.add.maxTotalThreadsPerThreadgroup)
        encoder.setComputePipelineState(pipelines.add)
        encoder.dispatchThreadgroups(
            MTLSize(width: (threads + width - 1) / width, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
        encoder.setComputePipelineState(pipelines.write)
        let group = MTLSize(width: 16, height: 16, depth: 1)
        encoder.dispatchThreadgroups(
            MTLSize(
                width: atlas.width / group.width, height: atlas.height / group.height, depth: 1),
            threadsPerThreadgroup: group)
        encoder.endEncoding()
        return true
    }
}

/// When the density grid is filled anew. Each particle reads it at its part's turn alone
/// (`HalfSteer`), so on a fast display a flock that steps in parts has it filled in every other step,
/// and what else runs at times (`HandingTurns`, `WhiteCount`) takes the steps between.
struct GridTurns {
    /// What the grid holds, which a step that changes it fills at once.
    struct Filling: Equatable {
        var drawn: Int
        var stride: Float
        var hasSpecies: Bool
    }

    /// The grid's shift in cells where it was last filled (`FlockUniforms.gridShift`).
    private(set) var shift = SIMD4<Float>.zero
    /// Whether this step fills it, and whether it takes turns at it.
    private(set) var (fills, takesTurns) = (true, false)
    private var next = SIMD4<Float>.zero
    private var filled: Filling?

    /// Starts a step of a flock in `parts`; `rests` where its turn is the others', if it `takesTurns`.
    mutating func step(_ filling: Filling, parts: Int, takesTurns: Bool, rests: Bool) {
        self.takesTurns = takesTurns && parts > 1
        next = GridSplat.shifted(next, parts: parts)
        fills = !(self.takesTurns && rests) || filling != filled
        if fills { (shift, filled) = (next, filling) }
    }

    /// Fills it where it lies, for a frame that steps no time.
    mutating func redraw() { (fills, takesTurns) = (true, false) }
}

extension GridSplat {
    /// The splat's kernels, a part of `FlockShaders.source` after the grid's and the species'
    /// functions.
    static let source = """
        constant float splatScale = \(scale);
        constant uint splatCells = \(ParticleSort.cells);
        constant uint splatEmpty = 0xFFFFFFFFu;

        // Each particle of the sample, every u.tone.w-th drawn as they lie, adds its velocity
        // times its weight and its weight to the sums of its cell's atlas pixel, and with
        // `kinds` & 1 its species' one-hot weight and its weight, as whole numbers of
        // 1/splatScale, each rounded alone, so they sum the same in any order. A particle
        // outside the grid adds nothing. Each run of a SIMD group's particles in the same cell,
        // as the sort lays them, adds up first, so the run's last takes the one atomic a value;
        // sorted, the sample is as even over the cells as it can be, and only its threads run
        // (ADR 0564). On a sort's step each thread also fills its place of the sort with the
        // particle the ranks give it (`ParticleSort.bindSplat`), the steer then reading them
        // sorted, and with `sizes.w` 2 writes its slot. With `kinds` & 2 the sample is read from
        // `sample`, and what of it is `behind` moved on by that.
        kernel void splatAdd(const device float4 *positions [[buffer(0)]],
                             const device float4 *velocities [[buffer(1)]],
                             constant FlockUniforms &u [[buffer(2)]],
                             constant uint &kinds [[buffer(3)]],
                             const device uint *identities [[buffer(4)]],
                             device atomic_int *sums [[buffer(5)]],
                             const device float4 *previous [[buffer(\(ParticleSort.splatPreviousIndex))]],
                             const device half4 *lights [[buffer(\(ParticleSort.splatLightsIndex))]],
                             constant uint4 &sizes [[buffer(9)]],
                             device float4 *toPositions [[buffer(10)]],
                             device float4 *toVelocities [[buffer(11)]],
                             device float4 *toPrevious [[buffer(12)]],
                             device half4 *toLights [[buffer(13)]],
                             device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                             device uint *toIdentities [[buffer(\(ParticleSort.spareIdentitiesIndex))]],
                             const device uint *sources [[buffer(\(ParticleSort.sourcesIndex))]],
                             device atomic_uint *lost [[buffer(\(FiniteFlock.index))]],
                             const device SampledParticle *sample
                                 [[buffer(\(CarriedFlock.splatIndex))]],
                             constant float2 &behind
                                 [[buffer(\(CarriedFlock.behindIndex.splat))]],
                             uint id [[thread_position_in_grid]],
                             ushort lane [[thread_index_in_simdgroup]],
                             ushort width [[threads_per_simdgroup]]) {
            if (sizes.w != 0u && id < sizes.y) {
                sortGatherOne(id, positions, velocities, previous, lights, sizes, toPositions,
                              toVelocities, toPrevious, toLights, slots, identities,
                              toIdentities, sources);
            }
            // A place not finite outside the sample is found on a sort's step.
            if (sizes.w != 0u && id < uint(u.grid.w) && notFinite(positions[id].xyz)) {
                noteLost(lost, uint(u.grid.w));
            }
            uint place = id;
            id *= uint(u.tone.w);
            uint pixel = splatEmpty;
            int4 add = int4(0);
            int4 species = int4(0);
            if (id < uint(u.grid.w)) {
                float4 stored;
                float3 velocity;
                if ((kinds & 2u) != 0u) {
                    SampledParticle taken = sample[place];
                    stored = float4(taken.place, taken.number);
                    velocity = float3(taken.v);
                    stored.xyz += velocity * secondsBehind(id, behind);
                } else {
                    stored = positions[id];
                    velocity = velocities[id].xyz;
                }
                if (sizes.w == 0u && notFinite(stored.xyz)) noteLost(lost, uint(u.grid.w));
                float3 cell = round(densityCellOf(stored.xyz, u));
                if (all(cell >= 0.0) && all(cell <= u.grid.x - 1.0)) {
                    float2 at = atlasPixel(cell.xy, cell.z, u) - 0.5;
                    pixel = uint(at.y) * uint(u.grid.x * u.grid.y) + uint(at.x);
                }
                if (pixel != splatEmpty) {
                    add = int4(rint(float4(velocity, 1.0) * u.bounds.z * splatScale));
                    if ((kinds & 1u) != 0u) {
                        uint kind = speciesOf(stored.w, u);
                        int weight = int(rint(u.bounds.z * splatScale));
                        species = int4(kind == 0u ? weight : 0, kind == 1u ? weight : 0,
                                       kind == 2u ? weight : 0, weight);
                    }
                }
            }
            // The runs numbered, so a lane adds in only what its own run holds.
            uint before = simd_shuffle_up(pixel, 1);
            uint run = simd_prefix_inclusive_sum(lane == 0 || before != pixel ? 1u : 0u);
            for (ushort reach = 1; reach < width; reach <<= 1) {
                int4 more = simd_shuffle_up(add, reach);
                bool same = lane >= reach && simd_shuffle_up(run, reach) == run;
                if (same) add += more;
                if ((kinds & 1u) != 0u) {
                    int4 moreSpecies = simd_shuffle_up(species, reach);
                    if (same) species += moreSpecies;
                }
            }
            uint after = simd_shuffle_down(pixel, 1);
            if (pixel == splatEmpty || (lane + 1 < width && after == pixel)) return;
            device atomic_int *cell = sums + pixel * 4u;
            device atomic_int *kindsCell = sums + (splatCells + pixel) * 4u;
            for (uint value = 0; value < 4u; value++) {
                if (add[value] != 0) {
                    atomic_fetch_add_explicit(&cell[value], add[value], memory_order_relaxed);
                }
                if (species[value] != 0) {
                    atomic_fetch_add_explicit(&kindsCell[value], species[value],
                                              memory_order_relaxed);
                }
            }
        }

        // Each atlas pixel's sums written to the atlas, and with `kinds` the species' to theirs.
        kernel void splatWrite(const device int4 *sums [[buffer(5)]],
                               constant uint &kinds [[buffer(3)]],
                               texture2d<half, access::write> atlas [[texture(0)]],
                               texture2d<half, access::write> species [[texture(1)]],
                               uint2 at [[thread_position_in_grid]]) {
            uint pixel = at.y * atlas.get_width() + at.x;
            atlas.write(half4(float4(sums[pixel]) * (1.0 / splatScale)), at);
            if ((kinds & 1u) != 0u) {
                species.write(half4(float4(sums[splatCells + pixel]) * (1.0 / splatScale)), at);
            }
        }

        """
}
