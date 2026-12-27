import Choreography
import Foundation
import Metal
import simd

/// Where the flocks that have parted from the body are, read back for the camera (`FlockPlaces`,
/// ADR 0643): the GPU sums the tempers' grid into blocks of cells with the occupancy's count, and a completion
/// handler reads them on a Metal thread, so nothing waits on the GPU. One count is on the GPU at a time.
/// `lock` guards what is read, so it's safe to share. At Camera Flocks 0 nothing runs and nothing is made.
final class FlockPlacesCount: @unchecked Sendable {
    static let blocksIndex = 0
    /// The cells along a side of a block.
    static let cells = TemperField.cells / FlockPlaces.side
    /// The seconds after which a count is too old to go by.
    static let stale: Float = 2
    private static let blocks = FlockPlaces.side * FlockPlaces.side * FlockPlaces.side
    /// What one cell of the density an even body would have is of the whole flock.
    private static let share: Float = {
        let cell = 2 * TemperField.halfWidth / Float(TemperField.cells)
        return cell * cell * cell / (4 / 3 * Float.pi)
    }()

    private let lock = NSLock()
    private(set) var buffer: MTLBuffer?
    private var pending = false
    private weak var carrier: MTLCommandBuffer?
    private var generation = 0
    private var places = FlockPlaces()
    private var countedAt: Float?

    /// Marks a count at `seconds` on its way in `commands`, and gives its number; nil while the last is.
    fileprivate func begin(_ device: MTLDevice, on commands: MTLCommandBuffer) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        guard !pending || carrier == nil else { return nil }
        if buffer == nil {
            buffer = device.makeBuffer(
                length: Self.blocks * MemoryLayout<FlockPlaces.Block>.stride,
                options: .storageModeShared)
        }
        guard buffer != nil else { return nil }
        (pending, carrier) = (true, commands)
        generation += 1
        return generation
    }

    /// Takes the count `number`, made at `seconds`.
    fileprivate func finish(_ number: Int, at seconds: Float) {
        lock.lock()
        defer { lock.unlock() }
        guard number == generation, let buffer else { return }
        pending = false
        let read = buffer.contents().bindMemory(to: FlockPlaces.Block.self, capacity: Self.blocks)
        let after = countedAt.map { seconds - $0 } ?? 0
        if after < 0 || after > Self.stale { places = FlockPlaces() }
        places.take(
            Array(UnsafeBufferPointer(start: read, count: Self.blocks)), share: Self.share,
            after: max(after, 0))
        countedAt = seconds
    }

    /// The places of the last count, carried on their way to `seconds`; none for one too old.
    func seen(at seconds: Float) -> FlockPlaces.Seen {
        lock.lock()
        defer { lock.unlock() }
        guard let countedAt, seconds >= countedAt, seconds - countedAt < Self.stale else {
            return FlockPlaces.Seen()
        }
        return places.seen.moved(seconds - countedAt)
    }

    static let source = """
        // The tempers' grid in blocks of cells, as `FlockPlaces.Block` lays one out.
        kernel void flockPlaces(texture3d<float, access::read> like
                                    [[texture(\(TemperField.likeIndex))]],
                                texture3d<float, access::read> going
                                    [[texture(\(TemperField.goingIndex))]],
                                device float4 *blocks [[buffer(\(blocksIndex))]],
                                uint3 block [[thread_position_in_grid]]) {
            float4 alike = 0.0;
            float4 moving = 0.0;
            float4 placed = 0.0;
            for (uint z = 0u; z < \(cells)u; z++) {
                for (uint y = 0u; y < \(cells)u; y++) {
                    for (uint x = 0u; x < \(cells)u; x++) {
                        uint3 cell = \(cells)u * block + uint3(x, y, z);
                        float4 going4 = going.read(cell);
                        float3 q = ((float3(cell) + 0.5) / float(temperSide) * 2.0 - 1.0) * temperReach;
                        alike += like.read(cell);
                        moving += going4;
                        placed += max(going4.w, 0.0) * float4(q, dot(q, q));
                    }
                }
            }
            uint at = 3u * (block.x + \(FlockPlaces.side)u * (block.y + \(FlockPlaces.side)u * block.z));
            blocks[at] = alike;
            blocks[at + 1u] = moving;
            blocks[at + 2u] = placed;
        }

        """
}

extension FlockRenderer {
    /// Sums where the flocks are into `like` and `going`'s blocks, for the camera; nothing while a drop
    /// has it, whose frames are each counted.
    func encodeFlockPlaces(
        on commands: MTLCommandBuffer, like: MTLTexture, going: MTLTexture
    ) {
        let count = swarmGrid.places
        guard tuning.float(.cameraFlocks) > 0, tuning.float(.cameraExplore) > 0,
            (direction?.compression ?? 0) <= 0, let kernel = pipelines.optional[.flockPlaces],
            let number = count.begin(device, on: commands),
            let encoder = commands.makeComputeCommandEncoder()
        else { return }
        encoder.setComputePipelineState(kernel)
        encoder.setTexture(like, index: TemperField.likeIndex)
        encoder.setTexture(going, index: TemperField.goingIndex)
        encoder.setBuffer(count.buffer, offset: 0, index: FlockPlacesCount.blocksIndex)
        let side = FlockPlaces.side
        encoder.dispatchThreadgroups(
            MTLSize(width: side / 4, height: side / 4, depth: side / 4),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        encoder.endEncoding()
        let at = seconds
        commands.addCompletedHandler { [count] _ in count.finish(number, at: at) }
    }
}
