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

    typealias Particles = (
        positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer, lights: MTLBuffer
    )

    /// The sort's compute pipelines, cached per device in `FlockPipelines`. Metal compute
    /// pipeline states are immutable once created.
    struct Pipelines: @unchecked Sendable {
        let count: MTLComputePipelineState
        let sums: MTLComputePipelineState
        let scan: MTLComputePipelineState
        let starts: MTLComputePipelineState
        let scatter: MTLComputePipelineState
        let restore: MTLComputePipelineState

        init(device: MTLDevice, library: MTLLibrary) throws {
            func pipeline(_ name: String) throws -> MTLComputePipelineState {
                try device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library))
            }
            count = try pipeline("sortCount")
            sums = try pipeline("sortBlockSums")
            scan = try pipeline("sortScan")
            starts = try pipeline("sortStarts")
            scatter = try pipeline("sortScatter")
            restore = try pipeline("sortRestore")
        }
    }

    private let pipelines: Pipelines
    /// Where each identity is now.
    let slots: MTLBuffer
    /// Each particle's identity, where it lies.
    private(set) var identities: MTLBuffer
    private var spareIdentities: MTLBuffer
    /// The buffers a sort writes into, which then swap with the particles'.
    private var spare: Particles
    /// Each cell's particles, then where its first goes, then the next free place in it; past
    /// them, each block's particles, then where its first goes.
    private let counts: MTLBuffer
    private let capacity: Int
    /// Whether the particles are out of identity order.
    private(set) var sorted = false

    init(device: MTLDevice, pipelines: Pipelines, capacity: Int) throws {
        self.pipelines = pipelines
        self.capacity = capacity
        guard
            let counts = device.makeBuffer(
                length: (Self.cells + 1 + Self.blocks) * MemoryLayout<UInt32>.size,
                options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the particles' sort.") }
        self.counts = counts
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
    /// spare.
    func encodeSort(_ particles: Particles, drawn: Int, on commands: MTLCommandBuffer)
        -> Particles?
    {
        guard let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.fill(buffer: counts, range: 0..<counts.length, value: 0)
        blit.endEncoding()
        guard let encoder = commands.makeComputeCommandEncoder() else { return nil }
        bind(encoder, particles, drawn: drawn)
        dispatch(encoder, pipelines.count)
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
        dispatch(encoder, pipelines.scatter)
        encoder.endEncoding()
        sorted = true
        return swap(particles)
    }

    /// Encodes `particles` put back in identity order on `commands`, and gives the buffers
    /// that hold them; `particles` become the spare.
    func encodeRestore(_ particles: Particles, on commands: MTLCommandBuffer) -> Particles? {
        guard let encoder = commands.makeComputeCommandEncoder() else { return nil }
        bind(encoder, particles, drawn: capacity)
        dispatch(encoder, pipelines.restore)
        encoder.endEncoding()
        sorted = false
        return swap(particles)
    }

    private func swap(_ particles: Particles) -> Particles {
        let made = spare
        spare = particles
        (identities, spareIdentities) = (spareIdentities, identities)
        return made
    }

    private func bind(_ encoder: MTLComputeCommandEncoder, _ particles: Particles, drawn: Int) {
        var sizes = SIMD2(UInt32(drawn), UInt32(capacity))
        encoder.setBuffer(particles.positions, offset: 0, index: 0)
        encoder.setBuffer(particles.velocities, offset: 0, index: 1)
        encoder.setBuffer(particles.previous, offset: 0, index: 4)
        encoder.setBuffer(particles.lights, offset: 0, index: 5)
        encoder.setBuffer(counts, offset: 0, index: 8)
        encoder.setBytes(&sizes, length: MemoryLayout<SIMD2<UInt32>>.size, index: 9)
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

    /// One thread a particle the buffers hold, in whole threadgroups.
    private func dispatch(
        _ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState
    ) {
        let width = min(256, pipeline.maxTotalThreadsPerThreadgroup)
        encoder.setComputePipelineState(pipeline)
        encoder.dispatchThreadgroups(
            MTLSize(width: (capacity + width - 1) / width, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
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

        // Counts each cell's particles. `sizes` holds the identities drawn and the particles
        // the buffers hold.
        kernel void sortCount(const device float4 *positions [[buffer(0)]],
                              device atomic_uint *counts [[buffer(8)]],
                              constant uint2 &sizes [[buffer(9)]],
                              const device uint *identities [[buffer(\(identitiesIndex))]],
                              uint id [[thread_position_in_grid]]) {
            if (id >= sizes.y) return;
            uint cell = sortCell(positions[id].xyz, identities[id], sizes.x);
            atomic_fetch_add_explicit(&counts[cell], 1u, memory_order_relaxed);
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

        // Moves each particle to the next free place in its cell, and notes where its
        // identity went.
        kernel void sortScatter(const device float4 *positions [[buffer(0)]],
                                const device float4 *velocities [[buffer(1)]],
                                const device float4 *previous [[buffer(4)]],
                                const device half4 *lights [[buffer(5)]],
                                device atomic_uint *cursors [[buffer(8)]],
                                constant uint2 &sizes [[buffer(9)]],
                                device float4 *toPositions [[buffer(10)]],
                                device float4 *toVelocities [[buffer(11)]],
                                device float4 *toPrevious [[buffer(12)]],
                                device half4 *toLights [[buffer(13)]],
                                device uint *slots [[buffer(\(slotsIndex))]],
                                const device uint *identities [[buffer(\(identitiesIndex))]],
                                device uint *toIdentities [[buffer(\(spareIdentitiesIndex))]],
                                uint id [[thread_position_in_grid]]) {
            if (id >= sizes.y) return;
            float4 stored = positions[id];
            uint identity = identities[id];
            uint cell = sortCell(stored.xyz, identity, sizes.x);
            uint at = atomic_fetch_add_explicit(&cursors[cell], 1u, memory_order_relaxed);
            toPositions[at] = stored;
            toVelocities[at] = velocities[id];
            toPrevious[at] = previous[id];
            toLights[at] = lights[id];
            toIdentities[at] = identity;
            slots[identity] = at;
        }

        // Moves each particle back to the index of its identity.
        kernel void sortRestore(const device float4 *positions [[buffer(0)]],
                                const device float4 *velocities [[buffer(1)]],
                                const device float4 *previous [[buffer(4)]],
                                const device half4 *lights [[buffer(5)]],
                                constant uint2 &sizes [[buffer(9)]],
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

        """
}
