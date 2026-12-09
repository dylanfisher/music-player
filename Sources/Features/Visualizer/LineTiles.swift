import Metal

/// The particles' lines drawn in compute, tile by tile, on Apple GPUs (ADR 0251): worked out
/// once a particle, listed in the scene's tiles, and added up a tile at a time in threadgroup
/// memory into `scene`, which the last pass reads in place of the drawn lines.
final class LineTiles {
    /// A tile's side in pixels, and the threads that add one up: three counts a pixel of a
    /// 32 by 32 tile fill 12 KB of threadgroup memory.
    static let tileSide = 32
    static let tileThreads = 256
    /// The threads of the one threadgroup that scans the tiles' counts.
    static let scanThreads = 256
    /// A line as the shaders' `TileLine` holds it: two float2 ends and a half4 light.
    static let lineBytes = 24
    /// The list's room, in entries a particle, when made, and how much more than a frame's
    /// whole it is grown to once a frame's lines overflow it.
    static let entriesAParticle = 2
    static let growth = 1.5

    private let device: MTLDevice
    private let linePipeline: MTLComputePipelineState
    private let scanPipeline: MTLComputePipelineState
    private let scatterPipeline: MTLComputePipelineState
    private let rasterPipeline: MTLComputePipelineState
    private var lines: MTLBuffer
    private var list: MTLBuffer
    /// The lines listed at the last frame the GPU finished, which the list is grown to hold.
    private let total: MTLBuffer
    private var counts: MTLBuffer?
    private var starts: MTLBuffer?
    private(set) var scene: MTLTexture?

    init(device: MTLDevice, library: MTLLibrary, particles: Int) throws {
        self.device = device
        func pipeline(_ name: String) throws -> MTLComputePipelineState {
            try device.makeComputePipelineState(
                function: FlockRenderer.function(name, in: library))
        }
        linePipeline = try pipeline("tileLines")
        scanPipeline = try pipeline("tileScan")
        scatterPipeline = try pipeline("tileScatter")
        rasterPipeline = try pipeline("tileRaster")
        guard let total = device.makeBuffer(length: 4, options: .storageModeShared) else {
            throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.")
        }
        self.total = total
        (lines, list) = try Self.buffers(device, particles)
    }

    private static func buffers(_ device: MTLDevice, _ particles: Int) throws -> (
        MTLBuffer, MTLBuffer
    ) {
        guard
            let lines = device.makeBuffer(
                length: particles * lineBytes, options: .storageModePrivate),
            let list = device.makeBuffer(
                length: particles * entriesAParticle * 4, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        return (lines, list)
    }

    /// Makes the buffers again for `particles`, for a change of the count.
    func rebuild(particles: Int) throws {
        (lines, list) = try Self.buffers(device, particles)
    }

    /// Encodes the lines of `particles` particles, with `uniforms`, into `scene`, made the size
    /// of `width` by `height` when that changes; nil when the GPU couldn't make it.
    func encode(
        on commands: MTLCommandBuffer, uniforms: inout FlockUniforms,
        particles: (
            positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer,
            lights: MTLBuffer, count: Int
        ),
        width: Int, height: Int
    ) -> MTLTexture? {
        guard let scene = target(width: width, height: height), let counts, let starts else {
            return nil
        }
        // A frame whose lines overflowed the list drew only the first; the next has room.
        let listed = Int(total.contents().load(as: UInt32.self))
        if listed > list.length / 4,
            let grown = device.makeBuffer(
                length: Int(Double(listed) * Self.growth) * 4, options: .storageModePrivate)
        {
            list = grown
        }
        let side = Self.tileSide
        let tiles = MTLSize(
            width: (width + side - 1) / side, height: (height + side - 1) / side, depth: 1)
        var tileCount = UInt32(tiles.width * tiles.height)
        var capacity = UInt32(list.length / 4)
        guard let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.fill(buffer: counts, range: 0..<Int(tileCount) * 4, value: 0)
        blit.endEncoding()
        guard let encoder = commands.makeComputeCommandEncoder() else { return nil }
        let perParticle = MTLSize(
            width: (particles.count + Self.tileThreads - 1) / Self.tileThreads, height: 1,
            depth: 1)
        let group = MTLSize(width: Self.tileThreads, height: 1, depth: 1)
        encoder.setComputePipelineState(linePipeline)
        encoder.setBuffer(particles.positions, offset: 0, index: 0)
        encoder.setBuffer(particles.velocities, offset: 0, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.setBuffer(particles.previous, offset: 0, index: 4)
        encoder.setBuffer(particles.lights, offset: 0, index: 5)
        encoder.setBuffer(lines, offset: 0, index: 6)
        encoder.setBuffer(counts, offset: 0, index: 7)
        encoder.dispatchThreadgroups(perParticle, threadsPerThreadgroup: group)
        // The scan's own arguments go past the indices the other kernels read.
        encoder.setComputePipelineState(scanPipeline)
        encoder.setBuffer(starts, offset: 0, index: 10)
        encoder.setBytes(&tileCount, length: 4, index: 11)
        encoder.setBuffer(total, offset: 0, index: 12)
        encoder.dispatchThreadgroups(
            MTLSize(width: 1, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: Self.scanThreads, height: 1, depth: 1))
        encoder.setComputePipelineState(scatterPipeline)
        encoder.setBuffer(list, offset: 0, index: 8)
        encoder.setBytes(&capacity, length: 4, index: 9)
        encoder.dispatchThreadgroups(perParticle, threadsPerThreadgroup: group)
        encoder.setComputePipelineState(rasterPipeline)
        encoder.setTexture(scene, index: 0)
        encoder.dispatchThreadgroups(tiles, threadsPerThreadgroup: group)
        encoder.endEncoding()
        return scene
    }

    /// The lines' scene and the tiles' counts for a `width` by `height` scene, made again only
    /// when the size changes.
    private func target(width: Int, height: Int) -> MTLTexture? {
        if let scene, scene.width == width, scene.height == height { return scene }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: width, height: height,
            mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.shaderWrite, .shaderRead]
        let side = Self.tileSide
        let tiles = ((width + side - 1) / side) * ((height + side - 1) / side)
        scene = device.makeTexture(descriptor: descriptor)
        counts = device.makeBuffer(length: tiles * 4, options: .storageModePrivate)
        starts = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
        return scene
    }
}
