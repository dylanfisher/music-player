import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The particles' own light in the flash's chain (ADR 0519, 0539), on its two kernels alone.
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

        /// Each particle's brightest channel after a step of `dt`, each at `place`, with a light
        /// of `light` in the cells left of the grid's middle, turned `turned` of the way from the
        /// hit's hue, and none in the rest.
        func step(
            dt: Float, light: Float, turned: Float = 0, place: (Int) -> SIMD3<Float>
        ) throws -> [Float] {
            let lit = try harness.grid()
            let texel = SIMD4<Float>(light, light * turned, 0, 0.4 * light)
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
            return (0..<Self.count).map { after[4 * $0..<4 * $0 + 3].max()! }
        }
    }

    static let (litPlace, darkPlace) = (SIMD3<Float>(-0.8, 0, 0), SIMD3<Float>(0.8, 0, 0))

    /// The light goes where the particle goes. Half the particles are caught in a lit cell and
    /// carried out of it, and the other half drift in once the field is dark: the first half
    /// still shine and the second stay dark. Fails if a particle loses its light as it leaves.
    @Test func theLightTravelsWithTheParticle() throws {
        let flock = try Flock(SwarmHarness())
        let half = Flock.count / 2
        _ = try flock.step(dt: 1 / 60, light: 1) { $0 < half ? Self.litPlace : Self.darkPlace }
        var later: [Float] = []
        for _ in 0..<6 {
            later = try flock.step(dt: 1 / 60, light: 0) {
                $0 < half ? Self.darkPlace : Self.litPlace
            }
        }
        let carried = later[..<half].filter { $0 > 0.24 }.count
        #expect(carried > half * 9 / 10, "\(carried) of \(half) still lit")
        #expect(later[half...].allSatisfy { $0 < 0.21 })
    }

    /// The hit point is the brightest: over one body a particle in the seed's patch gets over
    /// twice what one three steps along an arm gets, and the light falls on from there. Fails if
    /// an arm keeps the hit's gain or the light a cell passes on.
    @Test func theLightIsMostAtTheHitAndFallsWithTheSteps() throws {
        let harness = try SwarmHarness()
        var most = [Float](repeating: 0, count: 64)
        for seed in [Float(7), 113, 400] {
            let run = try FlashChainTests.chain(harness, seed: seed, density: FlashChainTests.even)
            for cell in FlashChainTests.reached(run.state, from: .zero) {
                let state = run.state(cell.x, cell.y, cell.z)
                let steps = Int(state.w) & 63
                most[steps] = max(most[steps], state.x)
            }
        }
        // What a particle shows for a cell reached by `most`, once its light has risen.
        let shown = try [0, 3, 6, 12].map { steps -> Float in
            let flock = try Flock(harness)
            var lights: [Float] = []
            for _ in 0..<4 {
                lights = try flock.step(
                    dt: 1 / 60, light: most[steps], turned: 1 - exp(-Float(steps) / 7)
                ) { _ in Self.litPlace }
            }
            return lights.reduce(0, +) / Float(lights.count) - 0.2
        }
        print("the light at 0, 3, 6 and 12 steps: \(shown)")
        #expect(shown[0] > 2 * shown[1], "\(shown)")
        #expect(shown[1] > shown[2] && shown[2] > shown[3] && shown[3] > 0, "\(shown)")
    }

    /// A flock steered by halves (ADR 0536) is lit as one steered whole: the light the flash
    /// adds is within a tenth over its life, and steps no more from one step to the next. Fails
    /// if a half's light ages by one step's seconds, or twice. Over three hits, since each flash
    /// takes its own way through the flock: one alone gave a fifth less, another a fifth more.
    @Test func theLightOfAFlockSteeredByHalvesIsTheWholeOnes() throws {
        func added(halves: Bool, hit: Int) throws -> [Float] {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 32_768)
            made.tuning.silenceSwarm()
            made.tuning[.director] = 1
            made.tuning[.flashTravel] = 1
            made.halfSteer.least = 1
            made.halfSteer.isOff = !halves
            var sums: [Float] = []
            for frame in 0..<(hit + 60) {
                // After the flock has spread: a hit in the clumps it starts as fills them.
                made.directing = {
                    $0.flash.level = 1
                    $0.flash.size = frame == hit ? 1 : 0
                }
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(
                    features: HitTravelTests.features(frame), dt: 1 / 120, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                sums.append(try made.readLights().reduce(0) { $0 + max($1.x, $1.y, $1.z) })
            }
            return sums
        }
        let hits = [6, 40, 60]
        let whole = try hits.map { try added(halves: false, hit: $0) }
        let halves = try hits.map { try added(halves: true, hit: $0) }
        let (one, two) = (whole.joined().reduce(0, +), halves.joined().reduce(0, +))
        func most(_ runs: [[Float]]) -> Float {
            runs.flatMap { zip($0[20...], $0[19...]).map { abs($0 - $1) / $1 } }.max()!
        }
        print("light whole \(one), by halves \(two); steps \(most(whole)), \(most(halves))")
        #expect(abs(one - two) < 0.1 * one, "\(one), \(two)")
        #expect(most(halves) < most(whole) + 0.05, "\(most(whole)), \(most(halves))")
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
