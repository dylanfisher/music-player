import Choreography
import Metal

/// The particles laid out in memory by the grid cell they're in, every `steps` steps
/// (ADR 0251), so the steer pass's neighbors read the same cells of the grid and the tiles'
/// lines arrive near each other. Each particle keeps its identity, its index at the seed, in
/// `identities`, which the sort moves with it; `slots` holds where each identity now is.
/// Everything a particle's number picks reads its identity, and the draws whose sums depend on
/// order go by identity: the sprites and lines through `slots`. The splat (`GridSplat`) adds
/// whole numbers, in any order. So a sorted flock steps and draws to the bit as an unsorted one.
final class ParticleSort {
    /// Every how many steps the particles are sorted: the steer pass's gain from a sort holds
    /// in calm and macro flocks for 32 frames and more, and in a takeover's for 16.
    static let steps = 16
    /// The cells a particle is sorted into: the grid's, then one past them for those not drawn,
    /// so the drawn ones come first.
    static let cells = FlockRenderer.gridCells * FlockRenderer.gridCells * FlockRenderer.gridCells
    /// The buffer index the shaders read `slots` at.
    static let slotsIndex = 15
    /// The cells each thread of the scan adds up, the cells whose counts one threadgroup adds up,
    /// and how many such blocks the cells and the one past them make.
    static let cellsAThread = 4
    static let block = cellsAThread * LineTiles.scanThreads
    static let blocks = (cells + 1 + block - 1) / block
    /// The buffer index the sort's kernels read the blocks' sums at.
    static let blocksIndex = 16
    /// The buffer indices the shaders read `identities` at, and the sort writes their spare at.
    static let identitiesIndex = 17
    static let spareIdentitiesIndex = 18
    /// The buffer index the sort's kernels read the particles' ranks at.
    static let ranksIndex = 19
    /// The buffer indices the splat reads the previous positions and the lights at, for the
    /// sort it makes on its way (`bindSplat`): its own take the indices the sort's kernels
    /// read them at.
    static let splatPreviousIndex = 20
    static let splatLightsIndex = 21
    /// The buffer index `sortInvert` writes each place's particle at, and the splat reads it.
    static let sourcesIndex = 22
    /// The buffer index the sort's kernels read the slice they sort at.
    static let sliceIndex = 24
    /// The slices a big flock is sorted in, one at a time (`encodeSliceRanks`): every so manyth of
    /// the steer's blocks, so a particle keeps its turn (`HalfSteer`) and its half (`LineTurns`).
    /// Eight made the splat 0.06 ms longer, its neighbors in memory in more cells.
    static let slices = 4

    /// The names of the renderer's passes of the sort's two halves.
    static let rankPass = "cell rank"
    static let sortPass = "cell sort"

    typealias Particles = (
        positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer, lights: MTLBuffer
    )

    /// The sort's compute pipelines, cached per device in `FlockPipelines`. Metal compute
    /// pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let clear: MTLComputePipelineState
        let count: MTLComputePipelineState
        let sums: MTLComputePipelineState
        let scan: MTLComputePipelineState
        let starts: MTLComputePipelineState
        let scatter: MTLComputePipelineState
        let restore: MTLComputePipelineState
        let invert: MTLComputePipelineState
        let slots: MTLComputePipelineState
        let take: MTLComputePipelineState
        let put: MTLComputePipelineState
        let markTake: MTLComputePipelineState
        let markPut: MTLComputePipelineState
        let markRestore: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            func pipeline(_ name: String) throws -> MTLComputePipelineState {
                try device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library))
            }
            clear = try pipeline("sortClear")
            count = try pipeline("sortCount")
            sums = try pipeline("sortBlockSums")
            scan = try pipeline("sortScan")
            starts = try pipeline("sortStarts")
            scatter = try pipeline("sortScatter")
            restore = try pipeline("sortRestore")
            invert = try pipeline("sortInvert")
            slots = try pipeline("sortSlots")
            take = try pipeline("sortTake")
            put = try pipeline("sortPut")
            markTake = try pipeline("markTake")
            markPut = try pipeline("markPut")
            markRestore = try pipeline("markRestore")
        }
    }

    private let pipelines: Pipelines
    /// Where each identity is now, once `encodeSlots` has run since the splat last gathered
    /// without writing them.
    let slots: MTLBuffer
    /// Whether the splat gathered the particles since `slots` were written. Only the draws
    /// that go by identity read the slots, and a frame of the tiles has none: written in the
    /// gather, far apart, they made the sort's frame, the one that sets the p95, up to 0.3 ms
    /// longer (ADR 0251). A frame known to draw by them has the gather write them, which costs
    /// less than a pass of their own.
    private(set) var slotsStale = false
    /// Each particle's identity, where it lies.
    private(set) var identities: MTLBuffer
    private var spareIdentities: MTLBuffer
    /// The buffers a sort writes into, which then swap with the particles'.
    private var spare: Particles
    /// Each cell's particles, then where its first goes; past them, each block's particles, then
    /// where its first goes.
    private let counts: MTLBuffer
    /// Each particle's cell and its place among the cell's particles, as `encodeRanks` counted
    /// them, which the scatter moves it by.
    private let ranks: MTLBuffer
    /// The particle each place takes, which `sortInvert` makes from the ranks on the splat's
    /// encoder and the splat then gathers by.
    private let sources: MTLBuffer
    private let capacity: Int
    /// What each particle keeps beside its motion, which every sort moves with it.
    let marks: ParticleMarks
    /// Whether the particles are out of identity order.
    private(set) var sorted = false
    /// The count drawn that the ranks were made for, while they're the particles' as they lie.
    private(set) var ranked: Int?
    /// The slice ranked for `encodeSlice` to move, and the one ranked last.
    private(set) var slice: Slice?
    private var lastSlice = 0

    /// Every `slices`th block of the first `drawn` places, from the block `number` on.
    struct Slice {
        var number: Int
        var drawn: Int
        /// The particles in it: whole blocks but for the flock's last.
        var count: Int {
            let blocks = drawn / HalfSteer.block
            let whole = (blocks - number + slices - 1) / slices * HalfSteer.block
            return blocks % slices == number ? whole + drawn % HalfSteer.block : whole
        }
    }

    init(device: MTLDevice, pipelines: Pipelines, capacity: Int) throws {
        self.pipelines = pipelines
        self.capacity = capacity
        marks = ParticleMarks(device: device, capacity: capacity)
        guard
            let counts = device.makeBuffer(
                length: (Self.cells + 1 + Self.blocks) * MemoryLayout<UInt32>.size,
                options: .storageModePrivate),
            let ranks = device.makeBuffer(
                length: capacity * MemoryLayout<SIMD2<UInt32>>.stride,
                options: .storageModePrivate),
            let sources = device.makeBuffer(
                length: capacity * MemoryLayout<UInt32>.size, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the particles' sort.") }
        self.counts = counts
        self.ranks = ranks
        self.sources = sources
        (slots, spare, identities, spareIdentities) = try Self.buffers(device, capacity)
    }

    /// A sort for `capacity` particles, which the seed then fills in identity order.
    func remade(capacity: Int) throws -> ParticleSort {
        try ParticleSort(device: slots.device, pipelines: pipelines, capacity: capacity)
    }

    private static func buffers(_ device: MTLDevice, _ capacity: Int) throws -> (
        MTLBuffer, Particles, MTLBuffer, MTLBuffer
    ) {
        let length = capacity * MemoryLayout<SIMD4<Float>>.stride
        let numbers = capacity * MemoryLayout<UInt32>.size
        guard
            let slots = device.makeBuffer(length: numbers, options: .storageModePrivate),
            let identities = device.makeBuffer(length: numbers, options: .storageModePrivate),
            let spareIdentities = device.makeBuffer(length: numbers, options: .storageModePrivate),
            let positions = device.makeBuffer(length: length, options: .storageModePrivate),
            let velocities = device.makeBuffer(length: length, options: .storageModePrivate),
            let previous = device.makeBuffer(length: length, options: .storageModePrivate),
            let lights = device.makeBuffer(
                length: capacity * 4 * MemoryLayout<UInt16>.size, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the particles' sort.") }
        return (slots, (positions, velocities, previous, lights), identities, spareIdentities)
    }

    /// Encodes the sort of `particles`, the first `drawn` identities by cell and the rest after
    /// them, on `commands`, and gives the buffers that hold them sorted; `particles` become the
    /// spare. `previous` says whether the drawn particles' previous positions move too: not
    /// when the step after the sort writes them all anew.
    func encodeSort(
        _ particles: Particles, drawn: Int, previous: Bool, on commands: MTLCommandBuffer
    ) -> Particles? {
        guard encodeRanks(particles, drawn: drawn, on: commands) else { return nil }
        return encodeScatter(particles, previous: previous, on: commands)
    }

    /// Encodes the first half of a sort on `commands`: each particle's cell and its place among
    /// the cell's, and where each cell starts. Nothing but the sort reads them, so one frame
    /// can end with this half and the next make the other in its splat (`bindSplat`), each a
    /// part of the sort's time. Should the particles move between, they still lie where they did, so the
    /// places still make a permutation, ordered by where they were ranked.
    func encodeRanks(_ particles: Particles, drawn: Int, on commands: MTLCommandBuffer) -> Bool {
        guard let encoder = commands.makeComputeCommandEncoder() else { return false }
        bind(encoder, particles, drawn: drawn, previous: true)
        encodeRanks(encoder, count: capacity)
        encoder.endEncoding()
        (ranked, slice) = (drawn, nil)
        return true
    }

    /// The passes of `encodeRanks` over the `count` particles of what is bound.
    private func encodeRanks(_ encoder: MTLComputeCommandEncoder, count: Int) {
        // Cleared in compute: a blit between the frame's compute passes made the first frame
        // that ranked after the warm-up 3 ms longer.
        encoder.setComputePipelineState(pipelines.clear)
        encoder.dispatchThreadgroups(
            MTLSize(width: (Self.cells + 1 + Self.blocks + 255) / 256, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1))
        dispatch(encoder, pipelines.count, threads: count)
        // The counts made into where each cell starts: each block summed, the blocks' sums
        // scanned by one threadgroup, then each block scanned from its start.
        let group = MTLSize(width: LineTiles.scanThreads, height: 1, depth: 1)
        let blocks = MTLSize(width: Self.blocks, height: 1, depth: 1)
        encoder.setComputePipelineState(pipelines.sums)
        encoder.dispatchThreadgroups(blocks, threadsPerThreadgroup: group)
        encoder.setComputePipelineState(pipelines.scan)
        encoder.dispatchThreadgroups(
            MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: group)
        encoder.setComputePipelineState(pipelines.starts)
        encoder.dispatchThreadgroups(blocks, threadsPerThreadgroup: group)
    }

    /// Ranks the next slice of `particles`, already sorted once with `drawn` of them drawn, for
    /// `encodeSlice` to move in the next step. The whole flock at once made one frame in 32 take
    /// up to twice as long as the rest (ADR 0611).
    func encodeSliceRanks(_ particles: Particles, drawn: Int, on commands: MTLCommandBuffer) {
        guard sorted, let encoder = commands.makeComputeCommandEncoder() else { return }
        lastSlice = (lastSlice + 1) % Self.slices
        let next = Slice(number: lastSlice, drawn: drawn)
        bind(encoder, particles, next)
        encodeRanks(encoder, count: next.count)
        encoder.setBuffer(sources, offset: 0, index: Self.sourcesIndex)
        dispatch(encoder, pipelines.invert, threads: next.count)
        encoder.endEncoding()
        (ranked, slice) = (nil, next)
    }

    /// Moves the particles of the slice ranked in the step before to their places in it: laid
    /// out in order in the spare buffers, then put back. For a step that writes their previous
    /// positions anew. One whose place is not a number, which the splat's sample may miss, is put
    /// back in the body and counted in `lost`, as `FiniteFlock` does.
    func encodeSlice(_ particles: Particles, lost: MTLBuffer, on commands: MTLCommandBuffer) {
        guard let slice, let encoder = commands.makeComputeCommandEncoder() else { return }
        bind(encoder, particles, slice)
        encoder.setBuffer(sources, offset: 0, index: Self.sourcesIndex)
        encoder.setBuffer(lost, offset: 0, index: FiniteFlock.index)
        dispatch(encoder, pipelines.take, threads: slice.count)
        dispatch(encoder, pipelines.put, threads: slice.count)
        marks.encode(
            encoder, count: slice.count,
            back: { [self] in dispatch(encoder, pipelines.markPut, threads: slice.count) },
            move: { dispatch(encoder, pipelines.markTake, threads: slice.count) })
        encoder.endEncoding()
        self.slice = nil
        slotsStale = true
    }

    private func bind(
        _ encoder: MTLComputeCommandEncoder, _ particles: Particles, _ slice: Slice
    ) {
        bind(encoder, particles, drawn: slice.drawn, previous: false)
        var sizes = SIMD4(UInt32(slice.drawn), UInt32(slice.drawn), 0, UInt32(slice.count))
        encoder.setBytes(&sizes, length: MemoryLayout<SIMD4<UInt32>>.size, index: 9)
        var lanes = SIMD2(UInt32(slice.number), UInt32(Self.slices))
        encoder.setBytes(&lanes, length: MemoryLayout<SIMD2<UInt32>>.size, index: Self.sliceIndex)
    }

    private static func bindWhole(_ encoder: MTLComputeCommandEncoder) {
        var lanes = SIMD2<UInt32>(0, 1)
        encoder.setBytes(&lanes, length: MemoryLayout<SIMD2<UInt32>>.size, index: sliceIndex)
    }

    /// Encodes the second half of a sort, after `encodeRanks` on the same particles as they
    /// lie: each particle moved to its place. Gives the buffers that hold them sorted;
    /// `particles` become the spare.
    func encodeScatter(_ particles: Particles, previous: Bool, on commands: MTLCommandBuffer)
        -> Particles?
    {
        guard let drawn = ranked, let encoder = commands.makeComputeCommandEncoder() else {
            return nil
        }
        bind(encoder, particles, drawn: drawn, previous: previous)
        dispatch(encoder, pipelines.scatter)
        encoder.setBuffer(sources, offset: 0, index: Self.sourcesIndex)
        dispatch(encoder, pipelines.invert)
        marks.encode(encoder, count: capacity) { dispatch(encoder, pipelines.markTake) }
        encoder.endEncoding()
        sorted = true
        (ranked, slice) = (nil, nil)
        slotsStale = false
        return swap(particles)
    }

    /// Encodes `particles` put back in identity order on `commands`, and gives the buffers
    /// that hold them; `particles` become the spare.
    func encodeRestore(_ particles: Particles, on commands: MTLCommandBuffer) -> Particles? {
        guard let encoder = commands.makeComputeCommandEncoder() else { return nil }
        bind(encoder, particles, drawn: capacity, previous: true)
        dispatch(encoder, pipelines.restore)
        marks.encode(encoder, count: capacity) { dispatch(encoder, pipelines.markRestore) }
        encoder.endEncoding()
        sorted = false
        (ranked, slice) = (nil, nil)
        slotsStale = false
        return swap(particles)
    }

    /// Binds on the splat's `encoder` the sort's second half, made on its way from the ranks
    /// `encodeRanks` made for `particles` as they lie, with `scatters`, dispatched over all
    /// the particles the buffers hold (then `scattered(_:)`); without, the splat moves nothing.
    /// With, it first encodes the particle each place takes (`sortInvert`), so the splat fills
    /// each place in order, gathering, where a scatter wrote far apart: the sort's frame was
    /// the burst's slowest, its particles having changed cells most (ADR 0251).
    /// `previous` as in `encodeScatter`. With `slots`, the gather writes the slots too, for a
    /// frame that draws by them: `encodeSlots` would read the identities again in a pass of
    /// its own.
    func bindSplat(
        _ encoder: MTLComputeCommandEncoder, _ particles: Particles, scatters: Bool,
        previous: Bool, slots writesSlots: Bool
    ) {
        let drawn = scatters ? ranked ?? 0 : 0
        let gathers = scatters && ranked != nil
        var sizes = SIMD4(
            UInt32(drawn), UInt32(capacity), previous ? 1 : 0, gathers ? (writesSlots ? 2 : 1) : 0)
        encoder.setBytes(&sizes, length: MemoryLayout<SIMD4<UInt32>>.size, index: 9)
        guard gathers else {
            // The splat reads none of the sort's buffers then, so one of them stands in for
            // all: bound on every frame, the particles' spares and the rest made each frame of
            // a calm flock at 5120×2880 0.3 ms longer in the ratchet (ADR 0251).
            for index in [
                8, 10, 11, 12, 13, Self.slotsIndex, Self.spareIdentitiesIndex, Self.ranksIndex,
                Self.sourcesIndex, Self.splatPreviousIndex, Self.splatLightsIndex,
            ] {
                encoder.setBuffer(sources, offset: 0, index: index)
            }
            return
        }
        encoder.setBuffer(particles.previous, offset: 0, index: Self.splatPreviousIndex)
        encoder.setBuffer(particles.lights, offset: 0, index: Self.splatLightsIndex)
        encoder.setBuffer(counts, offset: 0, index: 8)
        encoder.setBuffer(spare.positions, offset: 0, index: 10)
        encoder.setBuffer(spare.velocities, offset: 0, index: 11)
        encoder.setBuffer(spare.previous, offset: 0, index: 12)
        encoder.setBuffer(spare.lights, offset: 0, index: 13)
        encoder.setBuffer(writesSlots ? slots : sources, offset: 0, index: Self.slotsIndex)
        encoder.setBuffer(spareIdentities, offset: 0, index: Self.spareIdentitiesIndex)
        encoder.setBuffer(ranks, offset: 0, index: Self.ranksIndex)
        encoder.setBuffer(sources, offset: 0, index: Self.sourcesIndex)
        Self.bindWhole(encoder)
        dispatch(encoder, pipelines.invert)
        marks.encode(encoder, count: capacity) { dispatch(encoder, pipelines.markTake) }
    }

    /// The buffers the splat moved `particles` into, sorted, after `bindSplat` with
    /// `scatters`, and with `slots` if it wrote them; `particles` become the spare.
    func scattered(_ particles: Particles, slots: Bool) -> Particles {
        sorted = true
        ranked = nil
        slotsStale = !slots
        return swap(particles)
    }

    /// Encodes `slots` written again from the identities as they lie, when the splat gathered
    /// the particles since they were last written; a draw that reads them encodes this first.
    func encodeSlots(on commands: MTLCommandBuffer) {
        guard slotsStale, let encoder = commands.makeComputeCommandEncoder() else { return }
        var sizes = SIMD4(0, UInt32(capacity), 0, 0)
        encoder.setBytes(&sizes, length: MemoryLayout<SIMD4<UInt32>>.size, index: 9)
        encoder.setBuffer(slots, offset: 0, index: Self.slotsIndex)
        encoder.setBuffer(identities, offset: 0, index: Self.identitiesIndex)
        dispatch(encoder, pipelines.slots)
        encoder.endEncoding()
        slotsStale = false
    }

    private func swap(_ particles: Particles) -> Particles {
        let made = spare
        spare = particles
        (identities, spareIdentities) = (spareIdentities, identities)
        return made
    }

    private func bind(
        _ encoder: MTLComputeCommandEncoder, _ particles: Particles, drawn: Int, previous: Bool
    ) {
        Self.bindWhole(encoder)
        var sizes = SIMD4(UInt32(drawn), UInt32(capacity), previous ? 1 : 0, 0)
        encoder.setBuffer(particles.positions, offset: 0, index: 0)
        encoder.setBuffer(particles.velocities, offset: 0, index: 1)
        encoder.setBuffer(particles.previous, offset: 0, index: 4)
        encoder.setBuffer(particles.lights, offset: 0, index: 5)
        encoder.setBuffer(counts, offset: 0, index: 8)
        encoder.setBytes(&sizes, length: MemoryLayout<SIMD4<UInt32>>.size, index: 9)
        encoder.setBuffer(ranks, offset: 0, index: Self.ranksIndex)
        encoder.setBuffer(spare.positions, offset: 0, index: 10)
        encoder.setBuffer(spare.velocities, offset: 0, index: 11)
        encoder.setBuffer(spare.previous, offset: 0, index: 12)
        encoder.setBuffer(spare.lights, offset: 0, index: 13)
        encoder.setBuffer(slots, offset: 0, index: Self.slotsIndex)
        encoder.setBuffer(
            counts, offset: (Self.cells + 1) * MemoryLayout<UInt32>.size, index: Self.blocksIndex)
        encoder.setBuffer(identities, offset: 0, index: Self.identitiesIndex)
        encoder.setBuffer(spareIdentities, offset: 0, index: Self.spareIdentitiesIndex)
    }

    /// `threads`, or one a particle the buffers hold, in whole threadgroups.
    private func dispatch(
        _ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState,
        threads: Int? = nil
    ) {
        let width = min(256, pipeline.maxTotalThreadsPerThreadgroup)
        encoder.setComputePipelineState(pipeline)
        encoder.dispatchThreadgroups(
            MTLSize(width: ((threads ?? capacity) + width - 1) / width, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
    }
}

extension FlockRenderer {
    /// Every how many steps the particles are sorted now: twice `sortSteps` for a big flock on a
    /// fast display, whose steps move them half as far (ADR 0595). A sort makes its frame and the
    /// one before, which ranks the particles, longer.
    var sortEvery: Int { trailTurns.turn == 0 ? sortSteps : 2 * sortSteps }

    /// Whether the flock, a big one sorted before, is sorted a slice at a time.
    var sortsInSlices: Bool {
        !sortsWhole && sorter.sorted && !sortDue && sortSteps >= 2 * ParticleSort.slices
            && particleCount >= halfSteer.least
    }

    /// Ranks the next slice when its turn comes (`SliceTurns`), for the next step to move.
    func encodeSliceRanks(on commands: MTLCommandBuffer) {
        let every = sortEvery / ParticleSort.slices
        guard sliceTurns.takes(every: every, strikes: halfSteer.isStruck) else { return }
        pass(ParticleSort.rankPass, commands) { commands in
            sorter.encodeSliceRanks(
                (positions, velocities, previous, lights), drawn: particleCount, on: commands)
        }
    }

    /// Moves the slice ranked in the step before; a step of zero, which keeps the last streaks,
    /// leaves it for the next.
    func encodeSlice(rests: Bool, on commands: MTLCommandBuffer) {
        // Each slice has had its turn; the flock is not due a whole sort when it next takes one.
        if sinceSort >= sortEvery { sinceSort = 0 }
        guard !rests, sorter.slice != nil else { return }
        pass(ParticleSort.sortPass, commands) { commands in
            sorter.encodeSlice(
                (positions, velocities, previous, lights), lost: splat.finite.lost, on: commands)
        }
    }
}

extension ParticleSort {
    /// The sort's kernels, the last part of `FlockShaders.source`, and the one-threadgroup
    /// scan the tiles share.
    static let source = """
        constant uint sortCells = \(cells);

        // The cell a particle is sorted into: its grid cell, z then y then x, or past them all
        // when its identity isn't drawn.
        static uint sortCell(float3 p, uint identity, uint drawn) {
            if (identity >= drawn) return sortCells;
            float side = \(FlockRenderer.gridCells).0;
            int3 cell = clamp(int3(floor((p / \(FlockSpace.gridHalfWidth) * 0.5 + 0.5) * side)),
                              0, \(FlockRenderer.gridCells - 1));
            return (uint(cell.z) * \(FlockRenderer.gridCells)u + uint(cell.y))
                * \(FlockRenderer.gridCells)u + uint(cell.x);
        }

        // The place of the particle that thread `at` of a pass over `slice` takes: every
        // `slice.y`th block of the steer's from `slice.x` on; 0 and 1 are the flock whole.
        static uint sortPlace(uint at, constant uint2 &slice) {
            return (at / \(HalfSteer.block)u * slice.y + slice.x) * \(HalfSteer.block)u
                + at % \(HalfSteer.block)u;
        }

        // Counts each cell's particles, and gives each its cell and its place among them.
        // `sizes` holds the identities drawn, the particles the buffers hold, and whether the
        // scatter moves the drawn particles' previous positions. Each run of a SIMD group's
        // particles in the same cell, as the last sort laid them, takes one atomic, its first,
        // for all of them, and each its place from that by its lane.
        kernel void sortCount(const device float4 *positions [[buffer(0)]],
                              device atomic_uint *counts [[buffer(8)]],
                              constant uint4 &sizes [[buffer(9)]],
                              const device uint *identities [[buffer(\(identitiesIndex))]],
                              device uint2 *ranks [[buffer(\(ranksIndex))]],
                              constant uint2 &slice [[buffer(\(sliceIndex))]],
                              uint at [[thread_position_in_grid]],
                              uint lane [[thread_index_in_simdgroup]],
                              uint width [[threads_per_simdgroup]]) {
            uint id = sortPlace(at, slice);
            bool held = id < sizes.y;
            uint cell = held ? sortCell(positions[id].xyz, identities[id], sizes.x) : ~0u;
            // The runs' masks are 32 lanes wide: a wider SIMD group (an AMD GPU's 64) takes an
            // atomic a particle instead.
            if (width > 32u) {
                if (held) {
                    ranks[at] = uint2(cell, atomic_fetch_add_explicit(&counts[cell], 1u,
                                                                      memory_order_relaxed));
                }
                return;
            }
            bool first = lane == 0u || simd_shuffle_up(cell, 1) != cell;
            uint firsts = uint(static_cast<simd_vote::vote_t>(simd_ballot(first)));
            // The lanes up to this one, and the first lane of the run after this one's.
            uint upTo = (2u << lane) - 1u;
            uint start = 31u - clz(firsts & upTo);
            uint later = firsts & ~upTo;
            uint end = later == 0u ? width : ctz(later);
            uint base = 0u;
            if (first && held) {
                base = atomic_fetch_add_explicit(&counts[cell], end - lane,
                                                 memory_order_relaxed);
            }
            base = simd_shuffle(base, ushort(start));
            if (held) ranks[at] = uint2(cell, base + lane - start);
        }

        // The inclusive scan of `sums`, one per thread, by one threadgroup.
        static void scanSums(threadgroup uint *sums, uint lane) {
            for (uint reach = 1u; reach < \(LineTiles.scanThreads)u; reach <<= 1) {
                uint add = lane >= reach ? sums[lane - reach] : 0u;
                threadgroup_barrier(mem_flags::mem_threadgroup);
                sums[lane] += add;
                threadgroup_barrier(mem_flags::mem_threadgroup);
            }
        }

        constant uint sortCellsAThread = \(cellsAThread)u;
        constant uint sortBlock = \(block)u;
        constant uint sortBlocks = \(blocks)u;

        // Clears the cells' and the blocks' counts.
        kernel void sortClear(device uint *counts [[buffer(8)]],
                              uint id [[thread_position_in_grid]]) {
            if (id < sortCells + 1u + sortBlocks) counts[id] = 0u;
        }

        // Each block of sortBlock cells' particles added up, one threadgroup a block, each
        // thread sortCellsAThread cells side by side.
        kernel void sortBlockSums(const device uint *counts [[buffer(8)]],
                                  device uint *blocks [[buffer(\(blocksIndex))]],
                                  uint block [[threadgroup_position_in_grid]],
                                  uint lane [[thread_position_in_threadgroup]]) {
            threadgroup uint sums[\(LineTiles.scanThreads)];
            uint first = block * sortBlock + lane * sortCellsAThread;
            uint last = min(first + sortCellsAThread, sortCells + 1u);
            uint sum = 0u;
            for (uint cell = first; cell < last; cell++) sum += counts[cell];
            sums[lane] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            scanSums(sums, lane);
            if (lane == \(LineTiles.scanThreads - 1)u) blocks[block] = sums[lane];
        }

        // The blocks' sums made into where each block's particles start, by one threadgroup:
        // each thread sums a run of blocks, the runs' sums are scanned, and each run written.
        kernel void sortScan(device uint *blocks [[buffer(\(blocksIndex))]],
                             uint lane [[thread_position_in_threadgroup]]) {
            threadgroup uint sums[\(LineTiles.scanThreads)];
            uint run = (sortBlocks + \(LineTiles.scanThreads)u - 1u) / \(LineTiles.scanThreads)u;
            uint first = lane * run;
            uint last = min(first + run, sortBlocks);
            uint sum = 0u;
            for (uint block = first; block < last; block++) sum += blocks[block];
            sums[lane] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            scanSums(sums, lane);
            uint at = sums[lane] - sum;
            for (uint block = first; block < last; block++) {
                uint count = blocks[block];
                blocks[block] = at;
                at += count;
            }
        }

        // Each block's counts made into where each of its cells' particles start, from where
        // the block starts.
        kernel void sortStarts(device uint *counts [[buffer(8)]],
                               const device uint *blocks [[buffer(\(blocksIndex))]],
                               uint block [[threadgroup_position_in_grid]],
                               uint lane [[thread_position_in_threadgroup]]) {
            threadgroup uint sums[\(LineTiles.scanThreads)];
            uint first = block * sortBlock + lane * sortCellsAThread;
            uint last = min(first + sortCellsAThread, sortCells + 1u);
            uint sum = 0u;
            for (uint cell = first; cell < last; cell++) sum += counts[cell];
            sums[lane] = sum;
            threadgroup_barrier(mem_flags::mem_threadgroup);
            scanSums(sums, lane);
            uint at = blocks[block] + sums[lane] - sum;
            for (uint cell = first; cell < last; cell++) {
                uint count = counts[cell];
                counts[cell] = at;
                at += count;
            }
        }

        // Moves particle `id` to its place in its cell, as `sortCount` ranked it, and notes
        // where its identity went. A drawn particle's previous position moves only when the
        // step won't write it anew from its position.
        static void sortScatterOne(uint id, const device float4 *positions,
                                   const device float4 *velocities,
                                   const device float4 *previous, const device half4 *lights,
                                   const device uint *starts, constant uint4 &sizes,
                                   device float4 *toPositions, device float4 *toVelocities,
                                   device float4 *toPrevious, device half4 *toLights,
                                   device uint *slots, const device uint *identities,
                                   device uint *toIdentities, const device uint2 *ranks) {
            uint identity = identities[id];
            uint2 rank = ranks[id];
            // Held inside the buffers, should the ranks be left from a frame that failed.
            uint at = min(starts[min(rank.x, sortCells)] + rank.y, sizes.y - 1u);
            toPositions[at] = positions[id];
            toVelocities[at] = velocities[id];
            if (sizes.z != 0u || identity >= sizes.x) toPrevious[at] = previous[id];
            toLights[at] = lights[id];
            toIdentities[at] = identity;
            slots[identity] = at;
        }

        // Each place's particle, from its rank: the scatter's permutation turned round.
        kernel void sortInvert(const device uint *starts [[buffer(8)]],
                               constant uint4 &sizes [[buffer(9)]],
                               const device uint2 *ranks [[buffer(\(ranksIndex))]],
                               device uint *sources [[buffer(\(sourcesIndex))]],
                               constant uint2 &slice [[buffer(\(sliceIndex))]],
                               uint at [[thread_position_in_grid]]) {
            uint id = sortPlace(at, slice);
            if (id >= sizes.y) return;
            uint2 rank = ranks[at];
            sources[min(starts[min(rank.x, sortCells)] + rank.y, sizes.y - 1u)] = id;
        }

        // Fills place `at` with the particle `sortInvert` gave it, as `sortScatterOne` moves
        // that particle there, reading it where it lies and writing the place in order. The
        // slots are written only with `sizes.w` 2, for a frame known to draw by them, and
        // otherwise left to `sortSlots`, for a draw that reads them.
        static void sortGatherOne(uint at, const device float4 *positions,
                                  const device float4 *velocities,
                                  const device float4 *previous, const device half4 *lights,
                                  constant uint4 &sizes,
                                  device float4 *toPositions, device float4 *toVelocities,
                                  device float4 *toPrevious, device half4 *toLights,
                                  device uint *slots, const device uint *identities,
                                  device uint *toIdentities, const device uint *sources) {
            // Held inside the buffers, should the places be left from a frame that failed.
            uint id = min(sources[at], sizes.y - 1u);
            uint identity = identities[id];
            toPositions[at] = positions[id];
            toVelocities[at] = velocities[id];
            if (sizes.z != 0u || identity >= sizes.x) toPrevious[at] = previous[id];
            toLights[at] = lights[id];
            toIdentities[at] = identity;
            if (sizes.w == 2u) slots[identity] = at;
        }

        // A slice's `sizes.w` particles laid out in their order at the front of the spare
        // buffers, and put back from there in its places.
        kernel void sortTake(const device float4 *positions [[buffer(0)]],
                             const device float4 *velocities [[buffer(1)]],
                             const device half4 *lights [[buffer(5)]],
                             constant uint4 &sizes [[buffer(9)]],
                             device float4 *toPositions [[buffer(10)]],
                             device float4 *toVelocities [[buffer(11)]],
                             device half4 *toLights [[buffer(13)]],
                             const device uint *identities [[buffer(\(identitiesIndex))]],
                             device uint *toIdentities [[buffer(\(spareIdentitiesIndex))]],
                             const device uint *sources [[buffer(\(sourcesIndex))]],
                             device atomic_uint *lost [[buffer(\(FiniteFlock.index))]],
                             uint at [[thread_position_in_grid]]) {
            if (at >= sizes.w) return;
            // Held inside the buffers, should the places be left from a frame that failed.
            uint id = min(sources[at], sizes.y - 1u);
            uint identity = identities[id];
            float4 stored = positions[id];
            bool isLost = notFinite(stored.xyz);
            if (isLost) {
                stored.xyz = mendedPlace(identity);
                atomic_fetch_add_explicit(&lost[3], 1u, memory_order_relaxed);
            }
            toPositions[at] = stored;
            toVelocities[at] = isLost ? float4(0.0) : velocities[id];
            toLights[at] = lights[id];
            toIdentities[at] = identity;
        }

        kernel void sortPut(device float4 *positions [[buffer(0)]],
                            device float4 *velocities [[buffer(1)]],
                            device half4 *lights [[buffer(5)]],
                            constant uint4 &sizes [[buffer(9)]],
                            const device float4 *fromPositions [[buffer(10)]],
                            const device float4 *fromVelocities [[buffer(11)]],
                            const device half4 *fromLights [[buffer(13)]],
                            device uint *identities [[buffer(\(identitiesIndex))]],
                            const device uint *fromIdentities [[buffer(\(spareIdentitiesIndex))]],
                            constant uint2 &slice [[buffer(\(sliceIndex))]],
                            uint at [[thread_position_in_grid]]) {
            if (at >= sizes.w) return;
            uint id = sortPlace(at, slice);
            positions[id] = fromPositions[at];
            velocities[id] = fromVelocities[at];
            lights[id] = fromLights[at];
            identities[id] = fromIdentities[at];
        }

        // Where each identity lies, from the identities as they lie, after a gather.
        kernel void sortSlots(constant uint4 &sizes [[buffer(9)]],
                              device uint *slots [[buffer(\(slotsIndex))]],
                              const device uint *identities [[buffer(\(identitiesIndex))]],
                              uint at [[thread_position_in_grid]]) {
            if (at >= sizes.y) return;
            slots[min(identities[at], sizes.y - 1u)] = at;
        }

        // The sort's second half, a thread a particle (`sortScatterOne`).
        kernel void sortScatter(const device float4 *positions [[buffer(0)]],
                                const device float4 *velocities [[buffer(1)]],
                                const device float4 *previous [[buffer(4)]],
                                const device half4 *lights [[buffer(5)]],
                                const device uint *starts [[buffer(8)]],
                                constant uint4 &sizes [[buffer(9)]],
                                device float4 *toPositions [[buffer(10)]],
                                device float4 *toVelocities [[buffer(11)]],
                                device float4 *toPrevious [[buffer(12)]],
                                device half4 *toLights [[buffer(13)]],
                                device uint *slots [[buffer(\(slotsIndex))]],
                                const device uint *identities [[buffer(\(identitiesIndex))]],
                                device uint *toIdentities [[buffer(\(spareIdentitiesIndex))]],
                                const device uint2 *ranks [[buffer(\(ranksIndex))]],
                                uint id [[thread_position_in_grid]]) {
            if (id >= sizes.y) return;
            sortScatterOne(id, positions, velocities, previous, lights, starts, sizes,
                           toPositions, toVelocities, toPrevious, toLights, slots, identities,
                           toIdentities, ranks);
        }

        // Moves each particle back to the index of its identity.
        kernel void sortRestore(const device float4 *positions [[buffer(0)]],
                                const device float4 *velocities [[buffer(1)]],
                                const device float4 *previous [[buffer(4)]],
                                const device half4 *lights [[buffer(5)]],
                                constant uint4 &sizes [[buffer(9)]],
                                device float4 *toPositions [[buffer(10)]],
                                device float4 *toVelocities [[buffer(11)]],
                                device float4 *toPrevious [[buffer(12)]],
                                device half4 *toLights [[buffer(13)]],
                                device uint *slots [[buffer(\(slotsIndex))]],
                                const device uint *identities [[buffer(\(identitiesIndex))]],
                                device uint *toIdentities [[buffer(\(spareIdentitiesIndex))]],
                                uint id [[thread_position_in_grid]]) {
            if (id >= sizes.y) return;
            uint identity = identities[id];
            toPositions[identity] = positions[id];
            toVelocities[identity] = velocities[id];
            toPrevious[identity] = previous[id];
            toLights[identity] = lights[id];
            toIdentities[identity] = identity;
            slots[identity] = identity;
        }

        """ + ParticleMarks.source
}
