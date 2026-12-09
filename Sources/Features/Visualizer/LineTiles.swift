import Metal

/// Lines drawn in compute, tile by tile, on Apple GPUs (ADR 0251): worked out once a line,
/// listed in the scene's tiles, and added up a tile at a time in threadgroup memory. The
/// particles' lines go into `scene`, which the last pass reads in place of the drawn lines;
/// the slow trails' segments into the trails' counts, faded and added to in place.
final class LineTiles {
    /// What the lines are: the particles' streaks, or the slow trails' segments.
    enum Kind {
        case particles, trails
    }

    /// A tile's side in pixels, and the threads that add one up: three counts a pixel of a
    /// 32 by 32 tile fill 12 KB of threadgroup memory.
    static let tileSide = 32
    static let tileThreads = 256
    /// The threads of the one threadgroup that scans the tiles' counts.
    static let scanThreads = 256
    /// A line as the shaders' `TileLine` holds it: two float2 ends and a half4 light.
    static let lineBytes = 24
    /// The list's room, in entries a line, when made, and how much more than a frame's
    /// whole it is grown to once a frame's lines overflow it.
    static let entriesALine = 2
    static let growth = 1.5

    private let device: MTLDevice
    private let kind: Kind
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
    private var size = (width: 0, height: 0)
    /// The particles' lines, for the last pass; nil for the trails.
    private(set) var scene: MTLTexture?

    /// Tiles for `kind`'s lines, at most one a particle of `particles`.
    init(device: MTLDevice, library: MTLLibrary, particles: Int, kind: Kind) throws {
        self.device = device
        self.kind = kind
        func pipeline(_ name: String) throws -> MTLComputePipelineState {
            try device.makeComputePipelineState(
                function: FlockRenderer.function(name, in: library))
        }
        linePipeline = try pipeline(kind == .particles ? "tileLines" : "trailLines")
        scanPipeline = try pipeline("tileScan")
        scatterPipeline = try pipeline("tileScatter")
        rasterPipeline = try pipeline(kind == .particles ? "tileRaster" : "trailRaster")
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
                length: particles * entriesALine * 4, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the lines' tiles.") }
        return (lines, list)
    }

    /// Makes the buffers again for `particles`, for a change of the count.
    func rebuild(particles: Int) throws {
        (lines, list) = try Self.buffers(device, particles)
    }

    /// Encodes `count` lines of the particles, with `uniforms`, for a `width` by `height`
    /// scene: the particles' into `scene`, made when the size changes, which it returns; the
    /// trails', the trailing share from `range`'s first particle, into `trails`. Nil when the
    /// GPU couldn't make what it needs.
    @discardableResult
    func encode(
        on commands: MTLCommandBuffer, uniforms: inout FlockUniforms,
        particles: (
            positions: MTLBuffer, velocities: MTLBuffer, previous: MTLBuffer, lights: MTLBuffer
        ), count: Int, width: Int, height: Int, range: SIMD2<UInt32> = .zero,
        trails: MTLBuffer? = nil
    ) -> MTLTexture? {
        guard prepare(width: width, height: height), let counts, let starts else { return nil }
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
        var lineCount = UInt32(count)
        var range = range
        guard let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.fill(buffer: counts, range: 0..<Int(tileCount) * 4, value: 0)
        blit.endEncoding()
        guard let encoder = commands.makeComputeCommandEncoder() else { return nil }
        let perLine = MTLSize(
            width: (count + Self.tileThreads - 1) / Self.tileThreads, height: 1, depth: 1)
        let group = MTLSize(width: Self.tileThreads, height: 1, depth: 1)
        encoder.setComputePipelineState(linePipeline)
        encoder.setBuffer(particles.positions, offset: 0, index: 0)
        encoder.setBuffer(particles.velocities, offset: 0, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.setBytes(&range, length: MemoryLayout<SIMD2<UInt32>>.size, index: 3)
        encoder.setBuffer(particles.previous, offset: 0, index: 4)
        encoder.setBuffer(particles.lights, offset: 0, index: 5)
        encoder.setBuffer(lines, offset: 0, index: 6)
        encoder.setBuffer(counts, offset: 0, index: 7)
        encoder.setBytes(&lineCount, length: 4, index: 13)
        if count > 0 { encoder.dispatchThreadgroups(perLine, threadsPerThreadgroup: group) }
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
        if count > 0 { encoder.dispatchThreadgroups(perLine, threadsPerThreadgroup: group) }
        encoder.setComputePipelineState(rasterPipeline)
        encoder.setTexture(scene, index: 0)
        encoder.setBuffer(trails, offset: 0, index: 14)
        encoder.dispatchThreadgroups(tiles, threadsPerThreadgroup: group)
        encoder.endEncoding()
        return scene
    }

    /// The tiles' counts for a `width` by `height` scene, and the particles' lines' scene,
    /// made again only when the size changes; false when the GPU couldn't make them.
    private func prepare(width: Int, height: Int) -> Bool {
        if size == (width, height) { return true }
        let side = Self.tileSide
        let tiles = ((width + side - 1) / side) * ((height + side - 1) / side)
        counts = device.makeBuffer(length: tiles * 4, options: .storageModePrivate)
        starts = device.makeBuffer(length: (tiles + 1) * 4, options: .storageModePrivate)
        if kind == .particles {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: FlockRenderer.pixelFormat, width: width, height: height,
                mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.shaderWrite, .shaderRead]
            scene = device.makeTexture(descriptor: descriptor)
            guard scene != nil else { return false }
        }
        guard counts != nil, starts != nil else { return false }
        size = (width, height)
        return true
    }
}
