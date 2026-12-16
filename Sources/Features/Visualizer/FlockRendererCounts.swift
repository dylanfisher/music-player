import Choreography
import Metal

/// The occupancy count of the grid the splat filled, and the figures it gives.
extension FlockRenderer {
    /// Counts the occupied cells of the atlas the last splat filled, and the frame's cells they
    /// fall in, into `count`'s buffers, zeroed.
    func encodeCount(
        _ encoder: MTLComputeCommandEncoder, uniforms: inout FlockUniforms,
        into count: OccupancyCount
    ) {
        encoder.setComputePipelineState(countPipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        encoder.setBuffer(count.buffer, offset: 0, index: 1)
        encoder.setBuffer(count.screen, offset: 0, index: 2)
        encoder.setBuffer(count.radii, offset: 0, index: 3)
        encoder.setBuffer(count.depths, offset: 0, index: 4)
        dispatchOverAtlas(encoder)
    }

    /// The share of the grid's cells inside the sphere that held particles at the last count,
    /// about twice a second; nil before the first.
    var occupancy: Float? { occupancyCount.share }

    /// The share of the frame's cells an occupied cell fell in at the last count; nil before
    /// the first.
    var litShare: Float? { occupancyCount.litShare }
    /// The last contrast of the frame counted, nil before the first count.
    var contrast: Float? { occupancyCount.contrast }
    /// The flock's reach at the last count, nil before the first.
    var flockReach: Float? { occupancyCount.reach }
    /// The focus figure of the light the last frame counted drew (`WhiteCount`), nil before the
    /// first or for a black frame.
    var focus: FocusFigure? { whiteCount.focus }
    /// The frame's fog at the last count (`CameraFloor.fog`), nil before the first.
    var measuredFog: Float? { occupancyCount.fog }

    /// The occupancy of the grid the last step filled, counted now and waited for; for the
    /// tests.
    func readOccupancy() throws -> Float { try readCounts().occupancy }

    /// The occupancy, the lit share, the contrast and the reach of the grid the last step
    /// filled, counted now and waited for; for the tests.
    func readCounts() throws -> (occupancy: Float, lit: Float, contrast: Float, reach: Float?) {
        let count = try OccupancyCount(device: device, sphereCells: Self.sphereCellCount)
        guard let commands = queue.makeCommandBuffer(), let number = count.begin(on: commands),
            let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't count the occupancy.") }
        guard var uniforms = lastStep else {
            throw VisualizerError(description: "No step has filled the grid to count.")
        }
        encodeCount(encoder, uniforms: &uniforms, into: count)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        count.finish(number)
        guard let share = count.share, let lit = count.litShare, let contrast = count.contrast
        else {
            throw VisualizerError(description: "The occupancy count didn't finish.")
        }
        return (share, lit, contrast, count.reach)
    }
}
