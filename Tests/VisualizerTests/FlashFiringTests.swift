import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The particles' own firing in the flash's chain (ADR 0519), on its two kernels alone.
@Suite(.largeStack) struct FlashFiringTests {
    /// 4,096 particles and the flashes `flashParticles` gives them, stepped by hand.
    struct Flock {
        static let count = 4096
        /// 0.2, 0.1 and 0.1 of light, as halves: Swift has no `Float16` on Intel.
        static let before = SIMD4<UInt16>(0x3266, 0x2E66, 0x2E66, 0)
        let harness: SwarmHarness
        let velocities: MTLBuffer
        let identities: MTLBuffer
        let held: MTLBuffer

        init(_ harness: SwarmHarness) throws {
            self.harness = harness
            velocities = try harness.buffer(
                [SIMD4<Float>](repeating: SIMD4(1, 0, 0, 0), count: Self.count))
            identities = try harness.buffer((0..<UInt32(Self.count)).map { $0 })
            held = try harness.buffer([UInt32](repeating: 0, count: Self.count))
        }

        /// The particles lit by over a fifth after a step of `dt`, each at `place`, with a flash
        /// of 1 that reached the cells left of the grid's middle `age` seconds ago, `steps` from
        /// its seed, and none in the rest.
        func step(
            dt: Float, age: Float, steps: Float, place: (Int) -> SIMD3<Float>
        ) throws -> Set<Int> {
            let lit = try harness.grid()
            let light = exp(-age / 0.25)
            let texel = SIMD4<Float>(light, light * steps / (steps + 6), 0, light * age)
            let side = SwarmHarness.cells
            let texels = (0..<side * side * side).map { $0 % side < side / 2 ? texel : .zero }
            texels.withUnsafeBytes {
                lit.replace(
                    region: MTLRegionMake3D(0, 0, 0, side, side, side), mipmapLevel: 0, slice: 0,
                    withBytes: $0.baseAddress!, bytesPerRow: side * 16,
                    bytesPerImage: side * side * 16)
            }
            let positions = try harness.buffer(
                (0..<Self.count).map {
                    SIMD4<Float>(place($0), (Float($0) + 0.5) / Float(Self.count))
                })
            let lights = try harness.buffer(
                [SIMD4<UInt16>](repeating: Self.before, count: Self.count))
            var uniforms = harness.uniforms(dt: dt)
            uniforms.grid.w = Float(Self.count)
            uniforms.flash = SIMD4(1, FlashField.cellsPerSecond, 0, 1)
            uniforms.flashOrigin = .zero
            try harness.run("flashParticles", count: Self.count) { encoder in
                encoder.setBuffer(positions, offset: 0, index: 0)
                encoder.setBuffer(velocities, offset: 0, index: 1)
                encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                encoder.setBuffer(lights, offset: 0, index: 5)
                encoder.setBuffer(held, offset: 0, index: FlashField.heldIndex)
                encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
                encoder.setTexture(lit, index: FlashField.stateIndices.grid)
            }
            let after = try FlockRenderer.widen(lights, count: Self.count * 4)
            return Set((0..<Self.count).filter { after[4 * $0..<4 * $0 + 3].max()! > 0.24 })
        }
    }

    static let (litPlace, darkPlace) = (SIMD3<Float>(-0.8, 0, 0), SIMD3<Float>(0.8, 0, 0))

    /// Along an arm a share of a lit cell's particles fire, not all, and not together: a
    /// crossing in, many of those lit two crossings on are still dark. At the seed many fire on
    /// the hit's own step. Fails if a lit cell lights every particle in it, or at once.
    @Test func aLitCellsParticlesFireApartAndNotAll() throws {
        let harness = try SwarmHarness()
        let crossing = 1 / FlashField.cellsPerSecond
        func fired(age: Float, steps: Float) throws -> Set<Int> {
            try Flock(harness).step(dt: 0, age: age, steps: steps) { _ in Self.litPlace }
        }
        let (early, later) = (
            try fired(age: crossing, steps: 12), try fired(age: 2 * crossing, steps: 12)
        )
        let seed = try fired(age: 0, steps: 0)
        print("fired of 4096: \(early.count), \(later.count) later, \(seed.count) at the seed")
        #expect(early.count > 400 && later.count < 3600, "\(early.count), \(later.count)")
        #expect(later.subtracting(early).count > 300, "\(later.subtracting(early).count)")
        #expect(seed.count > 1000 && seed.count < 3600, "\(seed.count)")
    }

    /// The light goes where the particle goes. Half the particles are caught in a lit cell and
    /// carried out of it, and the other half drift into it a tenth of a second behind its
    /// front: the first half still shine in the dark and the second stay dark. Fails if a
    /// cell lights what is in it, or a particle loses its flash as it leaves.
    @Test func theLightTravelsWithTheParticle() throws {
        let flock = try Flock(SwarmHarness())
        let half = Flock.count / 2
        _ = try flock.step(dt: 0, age: 0, steps: 0) { $0 < half ? Self.litPlace : Self.darkPlace }
        var later: Set<Int> = []
        for frame in 6..<12 {
            later = try flock.step(dt: 1 / 60, age: Float(frame) / 60, steps: 0) {
                $0 < half ? Self.darkPlace : Self.litPlace
            }
        }
        let carried = later.filter { $0 < half }.count
        #expect(carried > half / 2, "\(carried) of \(half) still lit")
        #expect(later.count == carried, "\(later.count - carried) lit by the cell they came to")
    }

    /// A flock raised in count has a flash of its own for each particle: past the count it had,
    /// particles light on the next hit, and under a strike of Chain Lightning that was running.
    /// Fails if the flashes keep the first flock's size, or the strike's front is lost with the
    /// grid a raise empties.
    @Test(arguments: [false, true]) func aRaisedFlockCatchesTheFlash(bolt: Bool) throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.flashTravel] = bolt ? 0 : 1
        made.tuning[.chainLightning] = bolt ? 1 : 0
        func step(_ frames: Int, dt: Float = 1 / 60) throws {
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<frames {
                made.directing = {
                    $0.flash.level = bolt ? 0 : 1
                    $0.flash.size = frame == 0 && dt > 0 && !bolt ? 1 : 0
                }
                made.encodeStep(features: HitTravelTests.features(frame), dt: dt, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
        if bolt {
            made.lightning.step(
                dt: 0, weight: 1, burst: 2, accent: 0, pulse: 0, orbs: [], accentsAllowed: true)
        }
        try step(10)
        #expect(made.lightning.isActive == bolt)
        try made.rebuild(capacity: 16_384)
        try step(10)
        #expect(made.lightning.isActive == bolt)
        try step(1, dt: 0)
        let lit = try made.readLights()
        made.steerUniforms = {
            $0.flash = .zero
            $0.lightning.x = 0
        }
        try step(1, dt: 0)
        let dark = try made.readLights()
        // The bolt turns a particle violet, which may be dimmer than its hit's light.
        let raised = (4096..<16_384).filter {
            bolt ? lit[$0] != dark[$0] : lit[$0].max() > 1.2 * dark[$0].max() + 0.01
        }
        print("a raised flock, bolt \(bolt): \(raised.count) lit")
        #expect(raised.count > 20, "\(raised.count) of the particles added are lit")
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
