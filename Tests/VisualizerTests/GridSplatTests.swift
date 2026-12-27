import Accelerate
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The splat in compute (ADR 0251) sums each cell's particles as whole numbers: the same as
/// the sums worked out here, and the same in any order the particles lie in, to the bit.
@Suite(.largeStack) struct GridSplatTests {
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
        for (at, particle) in flock.enumerated() where at % stride == 0 {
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
        let pipelines = try FlockPipelines.forDevice(device)
        let splat = try GridSplat(device: device, pipelines: pipelines.splat)
        // The sort the splat would make on a sort's step, not made here.
        let sort = try ParticleSort(
            device: device, pipelines: pipelines.sort, capacity: flock.count)
        let lights = try buffer([SIMD2<UInt32>](repeating: .zero, count: flock.count))
        var uniforms = uniforms
        let commands = try #require(renderer.makeCommandBuffer())
        splat.encode(
            positions: positions, velocities: velocities, identities: identities,
            drawn: flock.count, moved: nil, uniforms: &uniforms, atlas: grid,
            species: kinds ? species : nil,
            sort: {
                sort.bindSplat(
                    $0, (positions, velocities, positions, lights), scatters: false,
                    previous: false, slots: false)
            }, on: commands)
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
        // The grid unmoved, as `expected` lays out the cells.
        uniforms.gridShift = .zero
        let flock = Self.flock()
        // Bit for bit alike in one compare, which keeps the test inside its GPU budget; the
        // values are counted one by one only when they aren't.
        func wrong(_ a: [Float], _ b: [Float]) -> Int {
            let alike =
                a.count == b.count && !a.isEmpty
                && a.withUnsafeBytes { a in
                    b.withUnsafeBytes { memcmp(a.baseAddress!, $0.baseAddress!, a.count) == 0 }
                }
            return alike ? 0 : zip(a, b).filter { $0.bitPattern != $1.bitPattern }.count
        }
        for (name, order) in [("in runs", flock), ("shuffled", flock.shuffled())] {
            let expected = try Self.expected(order)
            #expect(expected.atlas.contains { $0 != 0 })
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

    /// The steer pass reads the density where the splat put it: one particle, splatted into
    /// the moved grid, finds its own cell's density at its position, all of it. A read of the
    /// grid unmoved would find a share of it across the cells about it.
    @Test func aParticleReadsTheDensityOfItsOwnCellOnTheMovedGrid() throws {
        let harness = try SwarmHarness()
        var uniforms = harness.uniforms()
        uniforms.grid.w = 1
        uniforms.bounds.z = Self.weight
        uniforms.tone.w = 1
        uniforms.species.y = 0
        uniforms.gridShift = SIMD4(0.4, 0.7, 0.2, 0)
        // At the center of a cell of the moved grid.
        let particle = Particle(
            cell: SIMD3(20, 30, 40),
            offset: -SIMD3(uniforms.gridShift.x, uniforms.gridShift.y, uniforms.gridShift.z),
            velocity: .zero, species: 0, identity: 0)
        let made = try Self.splat(
            [particle], renderer: harness.renderer, uniforms: uniforms, species: false)
        let at = SwarmHarness.pixel(20, 30, 40)
        let own = made.atlas[(at.y * Self.side + at.x) * 4 + 3]
        #expect(own > 0, "the splat put the particle in its cell of the moved grid")
        // The atlas as the steer pass's 3D grid reads it.
        let grid = try harness.grid()
        var cells = [SIMD4<Float>](repeating: .zero, count: Self.cells * Self.cells * Self.cells)
        for z in 0..<Self.cells {
            for y in 0..<Self.cells {
                for x in 0..<Self.cells {
                    let pixel = SwarmHarness.pixel(x, y, z)
                    let index = (pixel.y * Self.side + pixel.x) * 4
                    cells[(z * Self.cells + y) * Self.cells + x] = SIMD4(
                        made.atlas[index], made.atlas[index + 1], made.atlas[index + 2],
                        made.atlas[index + 3])
                }
            }
        }
        cells.withUnsafeBytes {
            grid.replace(
                region: MTLRegionMake3D(0, 0, 0, Self.cells, Self.cells, Self.cells),
                mipmapLevel: 0, slice: 0, withBytes: $0.baseAddress!,
                bytesPerRow: Self.cells * 16, bytesPerImage: Self.cells * Self.cells * 16)
        }
        let points = try harness.buffer([Self.position(particle)])
        let read = try harness.vectors(1, kernel: "probeDensity") { encoder, out in
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(points, offset: 0, index: 1)
            encoder.setTexture(grid, index: 0)
            encoder.setBuffer(out, offset: 0, index: 2)
        }
        #expect(abs(read[0].w - own) < 0.01 * own, "read \(read[0].w), its cell \(own)")
    }

    /// A flock in parts on a fast display fills its grid in every other step, where it would have lain with
    /// one filled in all, so each part still finds it moved by the same between two of its turns. What
    /// changes the grid fills it at once, and a flock that steps whole fills it in every step.
    @Test func theGridIsFilledInEveryOtherFastStep() {
        var (turns, every, whole) = (GridTurns(), GridTurns(), GridTurns())
        var held = GridTurns.Filling(drawn: 10, stride: 1, hasSpecies: false)
        var shifts: [SIMD4<Float>] = []
        for step in 0..<24 {
            let rests = step % 2 == 1
            turns.step(held, parts: 6, takesTurns: true, rests: rests)
            every.step(held, parts: 6, takesTurns: false, rests: rests)
            whole.step(held, parts: 1, takesTurns: true, rests: rests)
            #expect(turns.fills == !rests && every.fills && whole.fills)
            #expect(rests || turns.shift == every.shift)
            shifts.append(turns.shift)
        }
        for step in 6..<24 {
            let moved = shifts[step] - shifts[step - 6] - GridSplat.shiftStep
            let off = moved - moved.rounded(.toNearestOrEven)
            #expect((off * off).sum() < 1e-8, "\(moved)")
        }
        held.hasSpecies = true
        turns.step(held, parts: 6, takesTurns: true, rests: true)
        #expect(turns.fills)
    }

    /// A dense slow flock, its crowd denser than it settles at everywhere, holds no lattice on
    /// the grid: the particles' positions have no more at the period of a cell than at periods
    /// near it, where held still, the grid packs them into knots, one a cell, and the period
    /// of a cell has more than three times the others.
    @Test func aDenseSlowFlockHoldsNoLatticeOnTheGrid() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 32768)
        var tuning = TuningValues()
        tuning[.director] = 0
        tuning.silenceSwarm()
        tuning[.crowdDensity] = 1
        tuning[.cohesion] = 1
        tuning[.topSpeed] = 0.1
        tuning[.lowestSpeed] = 0.02
        tuning[.flowStrength] = 0.2
        renderer.tuning = tuning
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<300 {
            renderer.encodeStep(features: SwarmRendererTests.quiet, dt: 1 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let positions = try renderer.readPositions()
        let cellsAUnit = Float(Self.cells) / (2 * FlockSpace.gridHalfWidth)
        /// The positions' Fourier amplitude at a period of `cells` cells, the mean of the three
        /// axes', over the particles inside the sphere and a little past it.
        func amplitude(_ cells: Float) -> Float {
            var sum = SIMD3<Float>.zero
            var sines = SIMD3<Float>.zero
            var count: Float = 0
            for position in positions {
                let p = SIMD3(position.x, position.y, position.z)
                if (p * p).sum() > 1.44 { continue }
                let phase = (p + FlockSpace.gridHalfWidth) * cellsAUnit / cells * 2 * .pi
                sum += SIMD3(cos(phase.x), cos(phase.y), cos(phase.z))
                sines += SIMD3(sin(phase.x), sin(phase.y), sin(phase.z))
                count += 1
            }
            return ((sum * sum + sines * sines).squareRoot() / count).sum() / 3
        }
        let near: [Float] = [0.7, 0.8, 0.9, 1.12, 1.25, 1.4]
        let others = near.map(amplitude).reduce(0, +) / Float(near.count)
        let grid = amplitude(1)
        #expect(grid < 2 * others, "at a cell \(grid), near it \(others)")
    }
}
