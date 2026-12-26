import Accelerate
import Metal

/// Reading the GPU's buffers and targets back, for the tests and the clips.
extension FlockRenderer {
    /// The particles' positions, read back; for the tests.
    func readPositions() throws -> [SIMD4<Float>] { try read(\.positions) }

    /// The particles' velocities, read back; for the tests.
    func readVelocities() throws -> [SIMD4<Float>] { try read(\.velocities) }

    /// Where the particles were before the last step, read back; for the tests.
    func readPreviousPositions() throws -> [SIMD4<Float>] { try read(\.previous) }

    private func read(_ buffer: KeyPath<FlockRenderer, MTLBuffer>) throws -> [SIMD4<Float>] {
        if buffer != \.velocities, carried.behind != nil, let commands = queue.makeCommandBuffer() {
            settleCarried(on: commands)
            commands.commit()
        }
        try restoreOrder()
        let buffer = self[keyPath: buffer]
        let length = particleCount * MemoryLayout<SIMD4<Float>>.stride
        guard let shared = device.makeBuffer(length: length, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the particles back.") }
        blit.copy(from: buffer, sourceOffset: 0, to: shared, destinationOffset: 0, size: length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let values = shared.contents().bindMemory(to: SIMD4<Float>.self, capacity: particleCount)
        return Array(UnsafeBufferPointer(start: values, count: particleCount))
    }

    /// An `rgba16Float` texture of this size to draw into offscreen.
    func makeTarget(width: Int, height: Int) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let target = device.makeTexture(descriptor: descriptor) else {
            throw VisualizerError(
                description: "The GPU couldn't make a \(width) by \(height) target.")
        }
        return target
    }

    /// `target`'s pixels as RGBA floats, rows from the top.
    func pixels(of target: MTLTexture) throws -> [Float] {
        let values = target.width * target.height * 4
        let rowBytes = target.width * 4 * MemoryLayout<UInt16>.size
        guard let shared = device.makeBuffer(length: values * 2, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the frame back.") }
        blit.copy(
            from: target, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: target.width, height: target.height, depth: 1),
            to: shared, destinationOffset: 0, destinationBytesPerRow: rowBytes,
            destinationBytesPerImage: rowBytes * target.height)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        return try Self.widen(shared, count: values)
    }

    /// Each particle's light, its rgb and its hit, widened from halves; for the tests.
    func readLights() throws -> [SIMD4<Float>] {
        try restoreOrder()
        let values = particleCount * 4
        guard let shared = device.makeBuffer(length: values * 2, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the lights back.") }
        blit.copy(from: lights, sourceOffset: 0, to: shared, destinationOffset: 0, size: values * 2)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let floats = try Self.widen(shared, count: values)
        return (0..<particleCount).map { SIMD4(floats[4 * $0..<4 * $0 + 4]) }
    }

    /// `count` halves in `shared` as floats. Swift has no `Float16` on Intel, so they are
    /// widened with vImage.
    static func widen(_ shared: MTLBuffer, count values: Int) throws -> [Float] {
        var floats = [Float](repeating: 0, count: values)
        let status = floats.withUnsafeMutableBytes { output in
            var source = vImage_Buffer(
                data: shared.contents(), height: 1, width: vImagePixelCount(values),
                rowBytes: values * 2)
            var destination = vImage_Buffer(
                data: output.baseAddress, height: 1, width: vImagePixelCount(values),
                rowBytes: values * 4)
            return vImageConvert_Planar16FtoPlanarF(&source, &destination, 0)
        }
        guard status == kvImageNoError else {
            throw VisualizerError(description: "Couldn't widen the halves: vImage \(status).")
        }
        return floats
    }

    /// The slow trails' picture as RGBA floats, the dark trails' darkness in alpha, nothing
    /// before one is drawn; for the tests.
    func readSlowTrails() throws -> [Float] {
        if let raster = slowTrailsRaster, let scene {
            return try trails(raster, width: scene.width, height: scene.height)
        }
        guard let slowTrails = slowTrailsTexture else { return [] }
        return try pixels(of: slowTrails)
    }

    /// The rasterizer's slow trails for a scene of this size, held tile by tile, as RGBA floats.
    func trails(_ raster: MTLBuffer, width: Int, height: Int) throws -> [Float] {
        guard let shared = device.makeBuffer(length: raster.length, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the trails back.") }
        blit.copy(
            from: raster, sourceOffset: 0, to: shared, destinationOffset: 0, size: raster.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let held = try Self.widen(shared, count: raster.length / 2)
        let side = LineTiles.tileSide
        let across = (width + side - 1) / side
        var values = [Float](repeating: 0, count: 4 * width * height)
        for y in 0..<height {
            for x in 0..<width {
                let tile = y / side * across + x / side
                let place = (tile * side + y % side) * side + x % side
                for channel in 0..<4 {
                    values[4 * (y * width + x) + channel] =
                        held[4 * place + channel] / Self.trailHalf
                }
            }
        }
        return values
    }
}
