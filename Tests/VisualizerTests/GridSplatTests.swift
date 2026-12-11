import Accelerate
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The splat in compute (ADR 0251) sums each cell's particles as whole numbers: the same as
/// the sums worked out here, and the same in any order the particles lie in, to the bit.
@Suite struct GridSplatTests {
    static let particles = 8192
    static let cells = FlockRenderer.gridCells
    static let side = cells * FlockRenderer.atlasColumns
    static let stride = 2
    static let weight: Float = 0.0335

    /// A particle: its cell, inside the grid or out of it, its offset within the cell, away
    /// from where it rounds to the next, its velocity, its species, and its identity.
    struct Particle {
        var cell: SIMD3<Int>
        var offset: SIMD3<Float>
        var velocity: SIMD3<Float>
        var species: Int
        var identity: Int
    }

    /// Runs of 1 to 40 particles in the same cell, some cells coming back after other runs,
    /// some outside the grid, so a SIMD group holds runs, repeats and particles that add
    /// nothing.
    static func flock() -> [Particle] {
        var random = SystemRandomNumberGenerator()
        var cells: [SIMD3<Int>] = []
        var made: [Particle] = []
        while made.count < particles {
            let cell: SIMD3<Int>
            if !cells.isEmpty && Int.random(in: 0..<4, using: &random) == 0 {
                cell = cells.randomElement(using: &random)!
            } else if Int.random(in: 0..<16, using: &random) == 0 {
                cell = SIMD3(-2, Int.random(in: 0..<Self.cells), Self.cells + 1)
            } else {
                cell = SIMD3(
                    Int.random(in: 0..<Self.cells), Int.random(in: 0..<Self.cells),
                    Int.random(in: 0..<Self.cells))
                cells.append(cell)
            }
            for _ in 0..<min(Int.random(in: 1...40, using: &random), particles - made.count) {
                made.append(
                    Particle(
                        cell: cell,
                        offset: SIMD3(
                            Float.random(in: -0.3...0.3), Float.random(in: -0.3...0.3),
                            Float.random(in: -0.3...0.3)),
                        velocity: SIMD3(
                            Float.random(in: -2...2), Float.random(in: -2...2),
                            Float.random(in: -2...2)),
                        species: Int.random(in: 0..<3), identity: made.count))
            }
        }
        return made
    }

    /// Where `particle` lies, as `cellOf` takes it back to its cell.
    static func position(_ particle: Particle) -> SIMD4<Float> {
        let at = SIMD3<Float>(particle.cell) + 0.5 + particle.offset
        let p = (at / Float(cells) - 0.5) * 2 * FlockSpace.gridHalfWidth
        // A number whose species, `fract(number * 3571) * 3`, is far from either edge.
        let number = (Float(particle.identity % 3000) + (Float(particle.species) + 0.5) / 3) / 3571
        return SIMD4(p, number)
    }

    /// The atlas and the species' atlas the splat makes of `flock`, as worked out here: each
    /// value rounded to whole numbers of 1/scale alone, summed, then made a half float.
    static func expected(_ flock: [Particle]) throws -> (atlas: [Float], species: [Float]) {
        var sums = [Int32](repeating: 0, count: side * side * 8)
        for particle in flock where particle.identity % stride == 0 {
            guard all(particle.cell .>= 0) && all(particle.cell .< cells) else { continue }
            let column = particle.cell.z % FlockRenderer.atlasColumns
            let row = particle.cell.z / FlockRenderer.atlasColumns
            let pixel =
                (row * cells + particle.cell.y) * side + column * cells + particle.cell.x
            let values =
                (SIMD4(particle.velocity, 1) * weight * GridSplat.scale).rounded(
                    .toNearestOrEven)
            let one = (weight * GridSplat.scale).rounded(.toNearestOrEven)
            for value in 0..<4 {
                sums[pixel * 8 + value] += Int32(values[value])
                if value == particle.species || value == 3 {
                    sums[pixel * 8 + 4 + value] += Int32(one)
                }
            }
        }
        let floats = sums.map { Float($0) * (1 / GridSplat.scale) }
        var atlas: [Float] = []
        var species: [Float] = []
        for pixel in 0..<(side * side) {
            atlas += floats[(pixel * 8)..<(pixel * 8 + 4)]
            species += floats[(pixel * 8 + 4)..<(pixel * 8 + 8)]
        }
        return (try halved(atlas), try halved(species))
    }

    /// `values` rounded to half floats, through vImage: Swift has no `Float16` on Intel.
    static func halved(_ values: [Float]) throws -> [Float] {
        var halves = [UInt16](repeating: 0, count: values.count)
        var out = [Float](repeating: 0, count: values.count)
        var input = values
        let width = vImagePixelCount(values.count)
        let status = input.withUnsafeMutableBytes { floats in
            halves.withUnsafeMutableBytes { half in
                out.withUnsafeMutableBytes { back in
                    var source = vImage_Buffer(
                        data: floats.baseAddress, height: 1, width: width,
                        rowBytes: values.count * 4)
                    var middle = vImage_Buffer(
                        data: half.baseAddress, height: 1, width: width,
                        rowBytes: values.count * 2)
                    var widened = vImage_Buffer(
                        data: back.baseAddress, height: 1, width: width,
                        rowBytes: values.count * 4)
                    let narrowed = vImageConvert_PlanarFtoPlanar16F(&source, &middle, 0)
                    guard narrowed == kvImageNoError else { return narrowed }
                    return vImageConvert_Planar16FtoPlanarF(&middle, &widened, 0)
                }
            }
        }
        try #require(status == kvImageNoError, "vImage \(status)")
        return out
    }

    /// The splat of `flock`, lying in its order, read back from both atlases; with `species`
    /// off, the species' atlas isn't written.
    static func splat(
        _ flock: [Particle], renderer: FlockRenderer, uniforms: FlockUniforms, species kinds: Bool
    ) throws -> (atlas: [Float], species: [Float]) {
        let device = renderer.device
        func buffer<T: BitwiseCopyable>(_ values: [T]) throws -> MTLBuffer {
            try #require(
                values.withUnsafeBytes {
                    device.makeBuffer(
                        bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
                })
        }
        let positions = try buffer(flock.map(position))
        let velocities = try buffer(flock.map { SIMD4($0.velocity, 0) })
        let identities = try buffer(flock.map { UInt32($0.identity) })
        func atlas() throws -> MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: FlockRenderer.pixelFormat, width: side, height: side,
                mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.shaderRead, .shaderWrite]
            return try #require(device.makeTexture(descriptor: descriptor))
        }
        let (grid, species) = (try atlas(), try atlas())
        let splat = try GridSplat(
            device: device, pipelines: FlockPipelines.forDevice(device).splat)
        var uniforms = uniforms
        let commands = try #require(renderer.makeCommandBuffer())
        splat.encode(
            positions: positions, velocities: velocities, identities: identities,
            drawn: flock.count, uniforms: &uniforms, atlas: grid, species: kinds ? species : nil,
            on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        return (try renderer.pixels(of: grid), kinds ? try renderer.pixels(of: species) : [])
    }

    /// The splat of a flock in runs of cells, and of the same flock shuffled, with the species
    /// and without: each is the sums worked out here, to the bit. A splat that blended in half
    /// floats, added a run's particles more than once or not at all, or added a particle
    /// outside the sample, half of each run, would miss them.
    @Test func theSplatSumsEachCellAsWholeNumbersInAnyOrder() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        let step = try #require(renderer.makeCommandBuffer())
        renderer.encodeStep(features: FlockRendererTests.loud, dt: 1 / 60, on: step)
        step.commit()
        step.waitUntilCompleted()
        var uniforms = try #require(renderer.lastStep)
        uniforms.grid.w = Float(Self.particles)
        uniforms.bounds.z = Self.weight
        uniforms.tone.w = Float(Self.stride)
        uniforms.species.y = 3
        let flock = Self.flock()
        let expected = try Self.expected(flock)
        #expect(expected.atlas.contains { $0 != 0 })
        func wrong(_ a: [Float], _ b: [Float]) -> Int {
            zip(a, b).filter { $0.bitPattern != $1.bitPattern }.count
        }
        for (name, order) in [("in runs", flock), ("shuffled", flock.shuffled())] {
            for species in [true, false] {
                let made = try Self.splat(
                    order, renderer: renderer, uniforms: uniforms, species: species)
                #expect(wrong(made.atlas, expected.atlas) == 0, "\(name), species \(species)")
                if species {
                    #expect(wrong(made.species, expected.species) == 0, "\(name)")
                }
            }
        }
    }
}
