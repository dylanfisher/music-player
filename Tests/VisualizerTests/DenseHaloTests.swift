import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Dense Light (ADR 0285) beside a very dense knot (plan item 4j): the last pass over a drawn
/// scene of two small knots far over the knee in a sparse body of orange and blue dots, the
/// shadows palette's two ends, as the hardware's lines and as the tiles'. `VISUALIZER_HALO_STILLS=<folder>` also writes each frame.
@Suite(.serialized, .largeStack)
struct DenseHaloTests {
    static let width = 432
    static let height = 1056
    static let knots = [SIMD2<Float>(150, 500), SIMD2<Float>(260, 520)]

    /// How far `point` lies outside the nearer knot of radius `radius`.
    static func outside(_ point: SIMD2<Float>, radius: Float) -> Float {
        knots.map { simd_distance(point, $0) - radius }.min() ?? 0
    }

    /// The scene: a dot in one pixel of four of the body, at `body`, and a knot at each of
    /// `centres` at `knot`, orange left of the middle and blue right of it. A `soft` knot
    /// falls off as a Gaussian, at 1 / e of its light at `radius`; another is solid to it.
    static func scene(
        device: MTLDevice, radius: Float, body: Float, knot: Float, soft: Bool = false,
        centres: [SIMD2<Float>] = knots
    ) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        var texels = [SIMD4<Float>](repeating: .zero, count: width * height)
        for y in 0..<height {
            for x in 0..<width {
                let point = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                let hue: SIMD3<Float> = x < width / 2 ? SIMD3(1, 0.5, 0.2) : SIMD3(0.3, 0.5, 1)
                let away = centres.map { simd_distance(point, $0) }.min() ?? .infinity
                let dot: Float = x % 2 == 0 && y % 2 == 0 ? body : 0
                let level: Float =
                    soft
                    ? max(knot * exp(-(away * away) / (radius * radius)), dot)
                    : (away <= radius ? knot : dot)
                texels[y * width + x] = SIMD4(hue * level, 0)
            }
        }
        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: texels,
            bytesPerRow: width * MemoryLayout<SIMD4<Float>>.stride)
        return texture
    }

    /// The figures of each block of `scene`, as the tiles' raster writes them.
    static let blocksProbe = """
        kernel void probeBlocks(texture2d<float, access::read> scene [[texture(0)]],
                                texture2d<half, access::write> blocks [[texture(1)]],
                                uint2 at [[thread_position_in_grid]]) {
            float4 lights;
            for (uint near = 0; near < 4u; near++) {
                float3 light = scene.read(
                    blockPoint(at, near, uint2(scene.get_width(), scene.get_height()) - 1u)).rgb;
                lights[near] = max(light.r, max(light.g, light.b));
            }
            blocks.write(half4(blockFigures(lights, 0.0), 0.0h, 0.0h), at);
        }
        """

    /// The light around each block of `scene`, by the tiles' kernels.
    static func around(
        _ scene: MTLTexture, uniforms: FlockUniforms, library: MTLLibrary,
        on commands: MTLCommandBuffer
    ) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rg16Float, width: width / LookAround.side,
            height: height / LookAround.side, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        let blocks = try #require(scene.device.makeTexture(descriptor: descriptor))
        (descriptor.width, descriptor.height) = LookAround.size(width: width, height: height)
        let around = try #require(scene.device.makeTexture(descriptor: descriptor))
        var uniforms = uniforms
        // No tile known to be dark.
        let bare = try #require(
            scene.device.makeBuffer(
                length: 4 * LineTiles.tiles(width: width, height: height),
                options: .storageModeShared))
        for name in ["probeBlocks", "lookAround"] {
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(
                try scene.device.makeComputePipelineState(
                    function: FlockRenderer.function(name, in: library)))
            encoder.setTexture(scene, index: 0)
            encoder.setTexture(blocks, index: 1)
            encoder.setTexture(around, index: 2)
            encoder.setBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBuffer(bare, offset: 0, index: LineTiles.bareIndex)
            encoder.dispatchThreadgroups(
                MTLSize(width: blocks.width, height: blocks.height, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
            encoder.endEncoding()
        }
        return around
    }

    /// `scene` through the last pass at `headroom`, with Dense Light at `dense`, as lines the
    /// hardware drew or, with `tiles`, as the tiles'.
    static func toned(
        _ scene: MTLTexture, headroom: Float, dense: Float, tiles: Bool = false
    ) throws -> [Float] {
        let renderer = try FlockRenderer(device: scene.device, particleCount: 64)
        renderer.tuning[.director] = 0
        var uniforms = renderer.makeUniforms(
            FlockRendererTests.quiet, dt: 0, headroom: headroom, width: width, height: height)
        uniforms.tone.z = 1
        uniforms.raster = tiles ? SIMD4(1, 0, 0, 0) : SIMD4(0, 1, 0, 0)
        uniforms.trail.w = 0
        uniforms.draw.z = 1
        uniforms.orbShape.z = 0
        uniforms.ceiling = SIMD4(1, 1, 0, 0)
        uniforms.dense.x = dense
        let library = try scene.device.makeLibrary(
            source: FlockShaders.tileSource + blocksProbe,
            options: FlockPipelines.compileOptions(accents: false))
        let target = try renderer.makeTarget(width: width, height: height)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = try FlockRenderer.function("screenVertex", in: library)
        descriptor.fragmentFunction = try FlockRenderer.function("toneFragment", in: library)
        descriptor.colorAttachments[0].pixelFormat = target.pixelFormat
        let pipeline = try scene.device.makeRenderPipelineState(descriptor: descriptor)
        let unused = try #require(
            scene.device.makeBuffer(length: 4096, options: .storageModeShared))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store
        let commands = try #require(renderer.makeCommandBuffer())
        let around =
            tiles
            ? try around(scene, uniforms: uniforms, library: library, on: commands) : scene
        let encoder = try #require(commands.makeRenderCommandEncoder(descriptor: pass))
        encoder.setRenderPipelineState(pipeline)
        for index in 0..<3 { encoder.setFragmentTexture(scene, index: index) }
        encoder.setFragmentTexture(around, index: 3)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        for index in 1..<6 { encoder.setFragmentBuffer(unused, offset: 0, index: index) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        return try renderer.pixels(of: target)
    }

    /// `pixels` over the flock's cap, written as `name` where the stills are asked for.
    static func write(_ pixels: [Float], headroom: Float, name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["VISUALIZER_HALO_STILLS"]
        else { return }
        let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue))
        let cap = min(headroom, knee + FlockRenderer.highlightRoom)
        var shown = pixels
        for at in shown.indices where at % 4 != 3 { shown[at] /= cap }
        try StillImage.writePNG(
            try StillImage.image(shown, width: width, height: height),
            to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    /// How far apart, as a share of their mean, the light lies towards the eight points of
    /// Dense Light's ring and half way between them, at the distance from `centre` where that
    /// is most, out to `radius`: the green channel's, since an orange core's red is at the cap.
    static func star(_ pixels: [Float], centre: SIMD2<Float>, radius: Float) -> Float {
        var worst: Float = 0
        for distance in stride(from: Float(3), through: radius - 2, by: 1) {
            var sides = [(sum: Float, count: Float)](repeating: (0, 0), count: 2)
            let reach = Int(distance) + 2
            for y in Int(centre.y) - reach...Int(centre.y) + reach {
                for x in Int(centre.x) - reach...Int(centre.x) + reach {
                    let way = SIMD2(Float(x) + 0.5, Float(y) + 0.5) - centre
                    guard abs(simd_length(way) - distance) < 1 else { continue }
                    let sixteenth = atan2(way.y, way.x) / (2 * .pi) * 16 + 16
                    let side = Int(sixteenth.rounded()) % 2
                    sides[side].sum += pixels[4 * (y * width + x) + 1]
                    sides[side].count += 1
                }
            }
            let means = sides.map { $0.sum / $0.count }
            worst = max(worst, abs(means[0] - means[1]) / ((means[0] + means[1]) / 2))
        }
        return worst
    }

    /// Round a knot's centre at a fixed distance, the light towards the points of Dense
    /// Light's ring and between them differs by no more than 0.05 of their mean: no star is drawn in
    /// the knot. Fails with every pixel's ring at one turn and radius, round a hard knot.
    @Test(arguments: [Float(1), 16], [false, true])
    func aKnotHoldsNoStar(headroom: Float, soft: Bool) throws {
        for tiles in [false, true] {
            try Self.expectNoStar(headroom: headroom, soft: soft, tiles: tiles)
        }
    }

    static func expectNoStar(headroom: Float, soft: Bool, tiles: Bool) throws {
        let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue))
        let centre = SIMD2<Float>(108, 500)
        for radius: Float in [14, 24, 40] {
            let scene = try Self.scene(
                device: FlockRenderer.systemDevice(), radius: radius, body: 1.8 * knee, knot: 60,
                soft: soft, centres: [centre])
            let on = try Self.toned(
                scene, headroom: headroom, dense: Float(Tune.denseLight.defaultValue),
                tiles: tiles)
            try Self.write(
                on, headroom: headroom,
                name:
                    "knot-h\(headroom)-r\(radius)-\(soft ? "soft" : "hard")\(tiles ? "-tiles" : "")"
            )
            let star = Self.star(on, centre: centre, radius: radius)
            print("star", headroom, radius, soft, tiles, star)
            #expect(
                star < 0.05,
                "\(star) at radius \(radius), \(headroom), soft \(soft), tiles \(tiles)")
        }
    }

    /// The SDR picture a snapshot keeps of an HDR screen's frame has the knee an SDR screen
    /// draws with, not the screen's knee's share of its headroom.
    @Test func theSecondToneKeepsItsOwnKnee() {
        let share = Float(Tune.knee.defaultValue)
        let screen = SIMD4<Float>(16, FlockRenderer.knee(headroom: 16, share: share), 1, 4)
        let second = FlockRenderer.secondTone(screen, headroom: 1, share: share)
        #expect(second == SIMD4(1, share, 1, 4), "\(second)")
    }

    /// Every body dot within two of Dense Light's reaches of a knot keeps at least 0.9 of the
    /// brightness of the body far from both, round a knot narrower than the reach and one
    /// wider, and the wider one still comes down. Fails with `denseAround` taking the plain
    /// mean of its eight points (the dots round a knot fall to about 0.8 of the body's or under),
    /// or leaving out only the three brightest, round the wider knot.
    @Test(arguments: [Float(1), 16], [false, true])
    func aKnotDarkensNoBodyRoundIt(headroom: Float, soft: Bool) throws {
        for radius: Float in [14, 24, 40] {
            for tiles in [false, true] {
                try Self.expectNoHalo(
                    headroom: headroom, radius: radius, soft: soft, tiles: tiles)
            }
        }
    }

    static func expectNoHalo(
        headroom: Float, radius: Float, soft: Bool, tiles: Bool
    ) throws {
        let knee = FlockRenderer.knee(headroom: headroom, share: Float(Tune.knee.defaultValue))
        let scene = try Self.scene(
            device: FlockRenderer.systemDevice(), radius: radius, body: 1.8 * knee, knot: 60,
            soft: soft)
        let on = try Self.toned(
            scene, headroom: headroom, dense: Float(Tune.denseLight.defaultValue), tiles: tiles)
        let off = try Self.toned(scene, headroom: headroom, dense: 0, tiles: tiles)
        try Self.write(
            on, headroom: headroom,
            name: "halo-h\(headroom)-r\(radius)-\(soft ? "soft" : "hard")\(tiles ? "-tiles" : "")")
        let reach = (FlockRenderer.denseReach * Float(Self.height)).rounded(.down)
        var far: [Float] = []
        var near = Float.infinity
        var knot: (on: Float, off: Float) = (0, 0)
        // A soft knot's own light runs out where it falls to a tenth of the body's.
        let edge = soft ? radius * log(60 / (0.18 * knee)).squareRoot() : radius
        for y in stride(from: 0, to: Self.height, by: 2) {
            for x in stride(from: 0, to: Self.width, by: 2) {
                let at = 4 * (y * Self.width + x)
                let light = max(on[at], on[at + 1], on[at + 2])
                let point = SIMD2(Float(x) + 0.5, Float(y) + 0.5)
                let outside = Self.outside(point, radius: edge)
                if Self.outside(point, radius: radius) <= 0 {
                    knot.on += light
                    knot.off += max(off[at], off[at + 1], off[at + 2])
                } else if outside > 0, outside <= 2 * reach {
                    // Each half against its own hue's far body.
                    if x < Self.width / 2 { near = min(near, light) }
                } else if x < Self.width / 2, outside > 4 * reach {
                    far.append(light)
                }
            }
        }
        let body = far.reduce(0, +) / Float(far.count)
        #expect(
            near >= 0.9 * body,
            "\(near) round a knot against \(body) at \(headroom), tiles \(tiles)")
        if radius > reach {
            #expect(knot.on < 0.995 * knot.off, "\(knot) at \(headroom), tiles \(tiles)")
        }
    }
}
