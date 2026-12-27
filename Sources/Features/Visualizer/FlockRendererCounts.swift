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

    /// What the frame of `uniforms` is seen by, for the count's knot; nil where the camera looks at
    /// the middle alone.
    func seenByCount(_ uniforms: FlockUniforms) -> CameraKnot.View? {
        guard let pose, tuning.float(.cameraExplore) > 0 else { return nil }
        return CameraKnot.View(
            projection: uniforms.viewProjection, right: pose.camera.right, up: pose.camera.up)
    }

    /// The share of the grid's cells inside the sphere that held particles at the last count,
    /// about twice a second; nil before the first.
    var occupancy: Float? { occupancyCount.share }

    /// The same of the body as if no flock had left it (`OccupancyCount.bodyShare`), which the clump
    /// line is held against.
    var bodyOccupancy: Float? { occupancyCount.bodyShare }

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
    func readCounts() throws -> (
        occupancy: Float, body: Float, parted: Float, lit: Float, contrast: Float, reach: Float?
    ) {
        let count = try OccupancyCount(device: device, sphereCells: Self.sphereCellCount)
        guard let commands = queue.makeCommandBuffer(), let number = count.begin(on: commands)
        else { throw VisualizerError(description: "The GPU couldn't count the occupancy.") }
        encodeParted(on: commands, into: count)
        guard let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't count the occupancy.") }
        guard var uniforms = lastStep else {
            throw VisualizerError(description: "No step has filled the grid to count.")
        }
        encodeCount(encoder, uniforms: &uniforms, into: count)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        count.finish(number)
        guard let share = count.share, let body = count.bodyShare, let lit = count.litShare,
            let contrast = count.contrast
        else {
            throw VisualizerError(description: "The occupancy count didn't finish.")
        }
        return (share, body, count.parted, lit, contrast, count.reach)
    }

    /// Counts the light the last pass draws of `scene` and, where the lines are in tiles, of
    /// `tiled` (`WhiteCount`), once the last count is in.
    func encodeWhites(
        _ uniforms: FlockUniforms, scene: MTLTexture, tiled: MTLTexture?,
        accented: FlockAccentPipelines.Built?, size: (width: Int, height: Int),
        on commands: MTLCommandBuffer
    ) {
        guard let number = whiteCount.begin(on: commands),
            let encoder = commands.makeComputeCommandEncoder()
        else { return }
        commands.addCompletedHandler { [whiteCount] _ in whiteCount.finish(number) }
        var toned = uniforms
        if let most = views.mostHeadroom {
            toned.tone = Self.secondTone(
                uniforms.tone, headroom: most, share: tuning.float(.knee))
        }
        let accents = Self.hasAccentRoom(toned) ? accented?.whites : nil
        encoder.setComputePipelineState(accents ?? pipelines.whitesPipeline)
        encoder.setTexture(scene, index: 0)
        encoder.setTexture(slowTrails ?? scene, index: 1)
        setTiled(encoder.setTexture, tiled, or: scene)
        setOrbReaches(encoder.setBytes, &toned, index: 5)
        encoder.setBytes(&toned, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        setOrbs(encoder.setBytes, index: 1)
        encoder.setBuffer(trailRaster ?? positions, offset: 0, index: 3)
        encoder.setBuffer(trailTiles?.bare ?? positions, offset: 0, index: 7)
        encoder.setBuffer(whiteCount.buffer, offset: 0, index: 4)
        var target = SIMD2(UInt32(size.width), UInt32(size.height))
        encoder.setBytes(&target, length: MemoryLayout<SIMD2<UInt32>>.size, index: 6)
        let side = 8 * WhiteCount.stride
        encoder.dispatchThreadgroups(
            MTLSize(
                width: (size.width + side - 1) / side, height: (size.height + side - 1) / side,
                depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
    }
}
