import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The particles' own firing in the flash's chain (ADR 0519), on its two kernels alone.
@Suite(.largeStack) struct FlashFiringTests {
    /// Which of 4,096 particles in the grid's middle `flashParticles` lights by over a fifth,
    /// `age` seconds after a flash of 1 reached every cell, `steps` from its seed.
    static func fired(_ harness: SwarmHarness, age: Float, steps: Float) throws -> Set<Int> {
        let count = 4096
        let lit = try harness.grid()
        let light = exp(-age / 0.25)
        let texel = SIMD4<Float>(light, light * steps / (steps + 6), 0, light * age)
        let side = SwarmHarness.cells
        let texels = [SIMD4<Float>](repeating: texel, count: side * side * side)
        texels.withUnsafeBytes {
            lit.replace(
                region: MTLRegionMake3D(0, 0, 0, side, side, side), mipmapLevel: 0, slice: 0,
                withBytes: $0.baseAddress!, bytesPerRow: side * 16, bytesPerImage: side * side * 16)
        }
        let positions = try harness.buffer(
            (0..<count).map { SIMD4<Float>(0, 0, 0, (Float($0) + 0.5) / Float(count)) })
        let velocities = try harness.buffer(
            [SIMD4<Float>](repeating: SIMD4(1, 0, 0, 0), count: count))
        let before = SIMD4<Float16>(0.2, 0.1, 0.1, 0)
        let lights = try harness.buffer([SIMD4<Float16>](repeating: before, count: count))
        var uniforms = harness.uniforms()
        uniforms.grid.w = Float(count)
        uniforms.flash = SIMD4(1, FlashField.cellsPerSecond, 0, 1)
        try harness.run("flashParticles", count: count) { encoder in
            encoder.setBuffer(positions, offset: 0, index: 0)
            encoder.setBuffer(velocities, offset: 0, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBuffer(lights, offset: 0, index: 5)
            encoder.setTexture(lit, index: FlashField.stateIndices.grid)
        }
        let after = lights.contents().bindMemory(to: SIMD4<Float16>.self, capacity: count)
        return Set((0..<count).filter { after[$0].max() > 1.2 * before.max() })
    }

    /// Along an arm a share of a lit cell's particles fire, not all, and not together: a
    /// crossing in, many of those lit two crossings on are still dark. At the seed many fire on
    /// the hit's own step. Fails if a lit cell lights every particle in it, or at once.
    @Test func aLitCellsParticlesFireApartAndNotAll() throws {
        let harness = try SwarmHarness()
        let crossing = 1 / FlashField.cellsPerSecond
        let early = try Self.fired(harness, age: crossing, steps: 12)
        let later = try Self.fired(harness, age: 2 * crossing, steps: 12)
        let seed = try Self.fired(harness, age: 0, steps: 0)
        print("fired of 4096: \(early.count), \(later.count) later, \(seed.count) at the seed")
        #expect(early.count > 400 && later.count < 3600, "\(early.count), \(later.count)")
        #expect(later.subtracting(early).count > 300, "\(later.subtracting(early).count)")
        #expect(seed.count > 1000 && seed.count < 3600, "\(seed.count)")
    }

    /// Over one body, a second after the hit the chain's light is under a fifth of its most.
    /// Fails if the arms keep their light a cell again, or carry it on as long.
    @Test func aChainsLightIsMostlyGoneByASecond() throws {
        let harness = try SwarmHarness()
        func light(_ steps: Int) throws -> Float {
            let run = try FlashChainTests.chain(
                harness, seed: 7, steps: steps, density: FlashChainTests.even)
            var sum: Float = 0
            for z in 0..<SwarmHarness.cells {
                for y in 0..<SwarmHarness.cells {
                    for x in 0..<SwarmHarness.cells { sum += run.light(x, y, z).x }
                }
            }
            return sum
        }
        let lights = try [6, 12, 18, 24, 60].map(light)
        print("the chain's light at 100, 200, 300, 400 and 1000 ms: \(lights)")
        #expect(lights[4] < 0.2 * lights.max()!, "\(lights)")
    }
}
