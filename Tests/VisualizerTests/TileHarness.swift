import Metal
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The line tiles' kernels run on particles placed in pixels, with the uniforms as the flock
/// makes them but for a view-projection that is the identity, so a clip position maps to the
/// scene's pixels directly.
struct TileHarness {
    let device: MTLDevice
    let library: MTLLibrary
    /// The library with the HDR accents' code, made with `accents`.
    let accentLibrary: MTLLibrary?
    let renderer: FlockRenderer
    let width: Int
    let height: Int

    init(width: Int, height: Int, accents: Bool = false) throws {
        device = try FlockRenderer.systemDevice()
        library = try device.makeLibrary(
            source: FlockShaders.tileSource, options: FlockPipelines.compileOptions(accents: false))
        accentLibrary =
            accents
            ? try device.makeLibrary(
                source: FlockShaders.tileSource,
                options: FlockPipelines.compileOptions(accents: true))
            : nil
        renderer = try FlockRenderer(device: device, particleCount: 64)
        // The uniforms are the panel's values, with no director answer scaling them.
        renderer.tuning[.director] = 0
        self.width = width
        self.height = height
    }

    /// A pixel position, in pixels from the top left, as the world position that lands on it.
    func world(_ pixel: SIMD2<Float>) -> SIMD4<Float> {
        SIMD4(pixel.x / Float(width) * 2 - 1, 1 - pixel.y / Float(height) * 2, 0, 0.5)
    }

    func uniforms(
        dt: Float, particles: Int, viewProjection: simd_float4x4 = simd_float4x4(1)
    ) -> FlockUniforms {
        var uniforms = renderer.makeUniforms(
            FlockRendererTests.quiet, dt: dt, headroom: 1, width: width, height: height)
        uniforms.viewProjection = viewProjection
        uniforms.draw = SIMD4(1, 0, 0, 0)
        uniforms.look = SIMD4(1, 1, 0, 0)
        uniforms.reach.z = 0
        uniforms.grid.w = Float(particles)
        uniforms.trail = SIMD4(1, 1, 0, 1)
        uniforms.raster = SIMD4(0, 0, 1, 0)
        // Every particle a tracer (ADR 0434), so each line is drawn as placed.
        uniforms.tracers = SIMD4(1, 0, 1, 1)
        return uniforms
    }

    private func buffer<T>(_ values: [T]) throws -> MTLBuffer {
        guard
            let made = values.withUnsafeBytes({
                device.makeBuffer(
                    bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
            })
        else { throw VisualizerError(description: "No buffer.") }
        return made
    }

    /// Where each of `count` particles lies, as `FlockRenderer.slots` holds it: in identity
    /// order, as the lines are given.
    private func identities(_ count: Int) throws -> MTLBuffer {
        try buffer((0..<UInt32(count)).map { $0 })
    }

    /// The particles' lines drawn by the hardware, as `drawVertex` and `drawFragment` do, into
    /// a target the scene's size: the rgb light of every pixel, rows from the top, and the
    /// total of it. With `sprite`, each is a sprite of that radius, as `spriteVertex` and
    /// `spriteFragment` draw it. With `accents`, as the HDR accents' pipelines draw it.
    func drawn(
        lines: [(from: SIMD2<Float>, to: SIMD2<Float>)], dt: Float, sprite: Float? = nil,
        accents: Bool = false
    ) throws -> (pixels: [Float], total: Float) {
        try drawn(
            world: lines.map { (world($0.from), world($0.to)) }, dt: dt,
            viewProjection: simd_float4x4(1), sprite: sprite, accents: accents)
    }

    /// As above for lines between world positions, seen through `viewProjection`.
    func drawn(
        world lines: [(from: SIMD4<Float>, to: SIMD4<Float>)], dt: Float,
        viewProjection: simd_float4x4, sprite: Float? = nil, accents: Bool = false
    ) throws -> (pixels: [Float], total: Float) {
        var uniforms = uniforms(dt: dt, particles: lines.count, viewProjection: viewProjection)
        if let sprite { uniforms.draw.y = sprite }
        let positions = try buffer(lines.map { $0.to })
        let previous = try buffer(lines.map { $0.from })
        let velocities = try buffer([SIMD4<Float>](repeating: .zero, count: lines.count))
        let lights = try buffer(
            [SIMD4<UInt16>](repeating: SIMD4(0x3C00, 0x3C00, 0x3C00, 0x3C00), count: lines.count))
        let descriptor = MTLRenderPipelineDescriptor()
        guard let from = accents ? accentLibrary : library else {
            throw VisualizerError(description: "No accents' library: make the harness with them.")
        }
        descriptor.vertexFunction = from.makeFunction(
            name: sprite == nil ? "drawVertex" : "spriteVertex")
        descriptor.fragmentFunction = from.makeFunction(
            name: sprite == nil ? "drawFragment" : "spriteFragment")
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = FlockRenderer.pixelFormat
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .one
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let target = try renderer.makeTarget(width: width, height: height)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        guard let commands = renderer.makeCommandBuffer(),
            let encoder = commands.makeRenderCommandEncoder(descriptor: pass)
        else { throw VisualizerError(description: "No encoder.") }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(positions, offset: 0, index: 0)
        encoder.setVertexBuffer(velocities, offset: 0, index: 1)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.setVertexBuffer(previous, offset: 0, index: 4)
        encoder.setVertexBuffer(lights, offset: 0, index: 5)
        encoder.setVertexBuffer(
            try identities(lines.count), offset: 0, index: ParticleSort.slotsIndex)
        if sprite == nil {
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: 2 * lines.count)
        } else {
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: lines.count)
        }
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        var total: Float = 0
        for pixel in 0..<width * height { total += pixels[4 * pixel] }
        return (pixels, total)
    }

    /// The scene `kind`'s lines make, one per `(from, to)` pair in pixels, over `dt` seconds:
    /// the rgb light of every pixel, rows from the top, and the total of it. With `share`, the
    /// trails' first identity and count, each line's identity is its index and only the share
    /// trails; without, every line trails. With `sprite`, each particle's is a sprite's capsule
    /// of that radius, or with `spots` as a big flock's are. With `accents`, the particles' tiles
    /// carry the HDR accents. `listed` hears the entries the lines took in the tiles' list.
    func run(
        _ kind: LineTiles.Kind, lines: [(from: SIMD2<Float>, to: SIMD2<Float>)], dt: Float,
        entries: Int = 4096, share: SIMD2<UInt32>? = nil, sprite: Float? = nil,
        accents: Bool = false, spots: Bool = false, listed: (Int) -> Void = { _ in }
    ) throws -> (pixels: [Float], total: Float) {
        try run(
            kind, world: lines.map { (world($0.from), world($0.to)) }, dt: dt,
            viewProjection: simd_float4x4(1), entries: entries, share: share, sprite: sprite,
            accents: accents, spots: spots, listed: listed)
    }

    /// As above for lines between world positions, seen through `viewProjection`.
    func run(
        _ kind: LineTiles.Kind, world lines: [(from: SIMD4<Float>, to: SIMD4<Float>)], dt: Float,
        viewProjection: simd_float4x4, entries: Int = 4096, share: SIMD2<UInt32>? = nil,
        sprite: Float? = nil, accents: Bool = false, spots: Bool = false,
        listed: (Int) -> Void = { _ in }
    ) throws -> (pixels: [Float], total: Float) {
        let tiles = try LineTiles(
            device: device, library: library, particles: lines.count, kind: kind)
        if spots { tiles.leastSpots = 0 }
        let accented =
            try accents
            ? accentLibrary.map {
                try LineTiles.Accented(device: device, library: $0)
            } : nil
        if accents && accented == nil {
            throw VisualizerError(description: "No accents' library: make the harness with them.")
        }
        try tiles.resizeList(entries: entries)
        var uniforms = uniforms(dt: dt, particles: lines.count, viewProjection: viewProjection)
        let positions = try buffer(lines.map { $0.to })
        let previous = try buffer(lines.map { $0.from })
        let velocities = try buffer([SIMD4<Float>](repeating: .zero, count: lines.count))
        let lights = try buffer(
            [SIMD4<UInt16>](repeating: SIMD4(0x3C00, 0x3C00, 0x3C00, 0x3C00), count: lines.count))
        let plane = width * height
        let trails = try trails(holding: 0)
        guard let commands = renderer.makeCommandBuffer() else {
            throw VisualizerError(description: "No command buffer.")
        }
        let encoded = tiles.encode(
            on: commands, uniforms: &uniforms,
            particles: (positions, velocities, previous, lights),
            slots: try identities(lines.count), identities: try identities(lines.count),
            count: lines.count,
            width: width, height: height,
            range: kind == .trails
                ? share ?? SIMD2(0, UInt32(lines.count))
                : sprite.map { SIMD2(UInt32(lines.count), $0.bitPattern) } ?? .zero,
            trails: kind == .trails ? trails : nil, accented: accented)
        commands.commit()
        commands.waitUntilCompleted()
        listed(tiles.lastListed)
        var pixels = [Float](repeating: 0, count: 4 * plane)
        if kind == .particles {
            guard encoded, let scene = tiles.scene else {
                throw VisualizerError(description: "No scene.")
            }
            pixels = try renderer.pixels(of: scene)
        } else {
            pixels = try renderer.trails(trails, width: width, height: height)
            for pixel in 0..<plane { pixels[4 * pixel + 3] = 0 }
        }
        var total: Float = 0
        for pixel in 0..<plane { total += pixels[4 * pixel] }
        return (pixels, total)
    }

    /// The mean count of the trails' pixels after `frames` frames of fading by `fade` with no
    /// lines, from `count` in each.
    func fadedTrails(from count: UInt32, by fade: Float, frames: Int) throws -> Float {
        let tiles = try LineTiles(device: device, library: library, particles: 1, kind: .trails)
        let positions = try buffer([SIMD4<Float>.zero])
        let velocities = try buffer([SIMD4<Float>.zero])
        let lights = try buffer([SIMD4<UInt16>.zero])
        let trails = try trails(holding: count)
        for frame in 0..<frames {
            var uniforms = uniforms(dt: 1.0 / 120, particles: 1)
            uniforms.fadeKeep = SIMD4(repeating: fade)
            uniforms.motion.w = Float(frame) / 120
            guard let commands = renderer.makeCommandBuffer() else {
                throw VisualizerError(description: "No command buffer.")
            }
            _ = tiles.encode(
                on: commands, uniforms: &uniforms,
                particles: (positions, velocities, positions, lights), slots: try identities(1),
                identities: try identities(1), count: 0, width: width, height: height,
                trails: trails)
            commands.commit()
            commands.waitUntilCompleted()
        }
        let mean = try meanCounts(trails)
        return (mean.x + mean.y + mean.z) / 3
    }

    /// The mean count of each of the trails' planes after `frames` frames of fading by `keeps`,
    /// the light's three and the dark trails', with no lines, from `count` in each.
    func fadedPlanes(from count: UInt32, keeps: SIMD4<Float>, frames: Int) throws -> SIMD4<Float> {
        let tiles = try LineTiles(device: device, library: library, particles: 1, kind: .trails)
        let positions = try buffer([SIMD4<Float>.zero])
        let lights = try buffer([SIMD4<UInt16>.zero])
        let trails = try trails(holding: count)
        for frame in 0..<frames {
            var uniforms = uniforms(dt: 1.0 / 120, particles: 1)
            uniforms.fadeKeep = keeps
            uniforms.motion.w = Float(frame) / 120
            guard let commands = renderer.makeCommandBuffer() else {
                throw VisualizerError(description: "No command buffer.")
            }
            _ = tiles.encode(
                on: commands, uniforms: &uniforms,
                particles: (positions, positions, positions, lights), slots: try identities(1),
                identities: try identities(1), count: 0, width: width, height: height,
                trails: trails)
            commands.commit()
            commands.waitUntilCompleted()
        }
        return try meanCounts(trails)
    }

    /// The slow trails' picture with `count` in each channel of each pixel.
    private func trails(holding count: UInt32) throws -> MTLBuffer {
        let length = FlockRenderer.trailLength(width: width, height: height)
        let light = Float(count) / FlockRenderer.rasterScale * FlockRenderer.trailHalf
        return try buffer([UInt16](repeating: Self.half(light), count: length / 2))
    }

    /// `value`, 0 or a power of two times a whole number under 2,048, as a half's bits: Swift has
    /// no `Float16` on Intel.
    private static func half(_ value: Float) -> UInt16 {
        guard value > 0 else { return 0 }
        return UInt16((value.bitPattern >> 13) - UInt32((127 - 15) << 10))
    }

    private func meanCounts(_ trails: MTLBuffer) throws -> SIMD4<Float> {
        let held = try renderer.trails(trails, width: width, height: height)
        var sums = SIMD4<Float>.zero
        for (index, value) in held.enumerated() { sums[index % 4] += value }
        return sums * (FlockRenderer.rasterScale / Float(width * height))
    }
}
