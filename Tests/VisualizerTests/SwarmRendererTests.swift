import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

extension TuningValues {
    /// Turns the swarm's effects off, for the tests of what they don't change: the panel's
    /// values at work with nothing else moving the flock.
    mutating func silenceSwarm() {
        for tune in SwarmRendererTests.swarm { self[tune] = 0 }
    }
}

/// The swarm's physics in the whole renderer (ADR 0259): what the weights do to the flock, and
/// that an effect at weight 0 makes and runs nothing.
@Suite struct SwarmRendererTests {
    static let particles = 8192
    static let dt: Float = 1 / 60
    static let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)

    /// A renderer with the director off and every swarm effect at 0, `with` set after.
    func renderer(
        particles: Int = particles, _ with: (inout TuningValues) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        var tuning = TuningValues()
        tuning[.director] = 0
        tuning.silenceSwarm()
        with(&tuning)
        made.tuning = tuning
        return made
    }

    static let swarm: [Tune] = [
        .swarmJitter, .slimeTrails, .cellEscape, .cellBranch, .cellExplode, .speciesLife,
        .planetGravity, .kickRipples, .excitationWaves, .macroEvents, .speedSpread,
    ]

    func step(
        _ renderer: FlockRenderer, _ count: Int, features: LiveFeatures = quiet,
        before: (FlockRenderer) -> Void = { _ in }
    ) throws {
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<count {
            before(renderer)
            renderer.encodeStep(features: features, dt: Self.dt, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
    }

    func positions(_ renderer: FlockRenderer) throws -> [SIMD3<Float>] {
        try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    // MARK: At weight 0

    @Test func anEffectAtWeightZeroMakesNoTextureAndRunsNoPass() throws {
        let renderer = try renderer()
        renderer.passTimes = PassTimes()
        try step(renderer, 30)
        #expect(!renderer.swarmGrid.holdsWaves && !renderer.swarmGrid.holdsSpecies)
        let names = Set(renderer.passTimes!.drain().keys)
        #expect(names.contains("steer"))
        #expect(!names.contains("swarm") && !names.contains("species"), "\(names)")
    }

    @Test func theDefaultsRunWavesAndGateSpeciesOnBusyDistinctBands() throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        // Calm music holds species off and builds no species atlas.
        try step(made, 5, features: Self.quiet)
        #expect(made.swarmGrid.holdsWaves)
        #expect(!made.swarmGrid.holdsSpecies, "quiet/idle starts with no species")
        #expect(Tune.speciesLife.defaultValue == 0.5)
        // Busy music with distinct bands brings species in on Apple GPUs, never on non-Apple.
        var shaping = AudioShaping()
        let commands = try #require(made.makeCommandBuffer())
        for frame in 0..<480 {
            let time = Double(frame) / 60
            var live = DirectorTests.hard(time)
            live.bands[12] = 0.05
            live.bands[13] = 0.05
            live.bands[14] = 0.05
            live.bands[15] = 0.05
            let features = shaping.features(
                live: live, mode: .live, smoothingSeconds: 0, dt: 1.0 / 60)
            made.encodeStep(features: features, dt: Self.dt, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        if made.device.supportsFamily(.apple1) {
            #expect(made.swarmGrid.holdsSpecies)
        } else {
            #expect(!made.swarmGrid.holdsSpecies)
        }
    }

    @Test func eachEffectIsBuiltOnlyWhenItsWeightIsAboveZero() throws {
        let waves = try renderer { $0[.excitationWaves] = 1 }
        try step(waves, 5)
        #expect(waves.swarmGrid.holdsWaves && !waves.swarmGrid.holdsSpecies)
        let slime = try renderer { $0[.slimeTrails] = 1 }
        slime.swarm.slime = 1
        try step(slime, 5)
        #expect(slime.swarmGrid.holdsWaves)
        let species = try renderer { $0[.speciesLife] = 1 }
        try step(species, 5)
        #expect(species.swarmGrid.holdsSpecies && !species.swarmGrid.holdsWaves)
    }

    @Test func theUniformsCarryThePanelTimesTheFramesAndNothingAtZero() throws {
        let renderer = try renderer {
            $0[.swarmJitter] = 1
            $0[.planetGravity] = 0.5
            $0[.cellEscape] = 0.5
        }
        func uniforms() -> FlockUniforms {
            renderer.makeUniforms(Self.quiet, dt: Self.dt, headroom: 1, width: 64, height: 64)
        }
        renderer.swarm = SwarmPhysics.Frame(
            noise: 2, alignment: 4, slimeSeconds: 5, slime: 0.5, cells: 0.5, gravity: 0.5)
        var made = uniforms()
        #expect(made.order.x == 2 && made.order.y == 3)
        #expect(made.orbit.x == 0.25 && made.cells.x == 0.25)
        #expect(made.wave.x == 0 && made.wave.z == 0 && made.species.x == 0)
        renderer.macroFrame = MacroEvents.Frame(
            weight: 0.5, kind: .grid, divide: 0, daughters: 3, radius: 0.8, release: 0)
        made = uniforms()
        #expect(made.macro == SIMD4(0.5, 3, 0, 0.8))
        renderer.macroFrame = .none
        #expect(uniforms().macro.x == 0)
    }

    // MARK: Jitter

    /// With every other force off, the mean change of velocity in a step is the noise's.
    @Test func theJitterMovesVelocitiesByAShareOfTheTopSpeed() throws {
        func change(_ jitter: Double) throws -> Float {
            let renderer = try renderer {
                $0[.swarmJitter] = jitter
                $0[.alignment] = 0
                $0[.cohesion] = 0
                $0[.separation] = 0
                $0[.flowStrength] = 0
                $0[.centerPull] = 0
                $0[.orbForces] = 0
                $0[.lowestSpeed] = 0
            }
            try step(renderer, 60)
            let before = try renderer.readVelocities()
            try step(renderer, 1)
            let after = try renderer.readVelocities()
            let changes = zip(before, after).map {
                simd_length(SIMD3($1.x - $0.x, $1.y - $0.y, $1.z - $0.z))
            }
            return changes.reduce(0, +) / Float(changes.count)
        }
        let none = try change(0)
        let some = try change(1)
        #expect(none < 1e-3, "\(none)")
        // At 1: 0.8 of the top speed a second, a step of 1/60 s.
        let expected = 0.8 * Tune.topSpeed.initial * Self.dt
        #expect(abs(some - expected) < 0.3 * expected, "\(some) against \(expected)")
    }

    // MARK: Macro-events

    @Test func aMacroSphereGathersTheWholeFlockAndALatticeSpreadsItOverTheGrid() throws {
        func extent(_ frame: MacroEvents.Frame) throws -> (mean: Float, farthest: Float) {
            let renderer = try renderer()
            renderer.macroFrame = frame
            try step(renderer, 240)
            let radii = try positions(renderer).map(simd_length)
            return (radii.reduce(0, +) / Float(radii.count), radii.max()!)
        }
        let none = try extent(.none)
        var sphere = MacroEvents.Frame()
        sphere.weight = 1
        sphere.kind = .sphere
        sphere.radius = MacroEvents.sphereRadius
        let gathered = try extent(sphere)
        #expect(gathered.farthest < 0.5, "\(gathered)")
        #expect(gathered.mean < none.mean / 2, "\(gathered) against \(none)")
        var lattice = sphere
        lattice.kind = .grid
        lattice.radius = MacroEvents.latticeExtent
        let spread = try extent(lattice)
        // The lattice reaches to its far corner, 0.4 along each axis, and a small sphere past it.
        let corner = 0.4 * Float(3).squareRoot() + 0.2
        #expect(spread.farthest < corner + 0.1, "\(spread)")
        #expect(spread.mean > gathered.mean, "\(spread) against \(gathered)")
    }

    // MARK: Cells, slime, gravity and the species

    /// A cell past the settling density swims off and bursts: the density the particles see,
    /// which the seed's clumps keep high, falls once it does, and more of the sphere fills.
    @Test func denseCellsEscapeAndBurstBackIntoTheField() throws {
        func seen(escape: Double, explode: Double) throws -> (density: Float, occupancy: Float) {
            let renderer = try renderer(particles: 65536) {
                $0[.cellEscape] = escape
                $0[.cellBranch] = escape
                $0[.cellExplode] = explode
                // A tight settling density, so the seed's clumps are past it.
                $0[.crowdDensity] = 1.3
            }
            try step(renderer, 240)
            let density = try renderer.readVelocities().map(\.w)
            return (density.reduce(0, +) / Float(density.count), try renderer.readOccupancy())
        }
        let still = try seen(escape: 0, explode: 0)
        let swum = try seen(escape: 1, explode: 0)
        let burst = try seen(escape: 0, explode: 1)
        let both = try seen(escape: 1, explode: 1)
        #expect(both.density < still.density * 0.95, "\(both) against \(still)")
        #expect(both.occupancy > still.occupancy * 1.03, "\(both) against \(still)")
        // Each alone does something too, and a burst alone needs no escape.
        #expect(swum.density < still.density && burst.density < still.density, "\(swum) \(burst)")
    }

    @Test func theSlimeGathersTheFlockIntoVeins() throws {
        func occupancy(_ slime: Double) throws -> Float {
            let renderer = try renderer(particles: 65536) {
                $0[.slimeTrails] = slime
                $0[.spread] = 1
            }
            renderer.swarm.slime = 1
            try step(renderer, 400)
            return try renderer.readOccupancy()
        }
        let field = try occupancy(0)
        let veins = try occupancy(1)
        #expect(veins < field * 0.95, "\(veins) against \(field)")
    }

    @Test func gravityBindsParticlesToTheOrbs() throws {
        func nearOrb(_ gravity: Double) throws -> Int {
            let renderer = try renderer(particles: 65536) { $0[.planetGravity] = gravity }
            renderer.swarm = SwarmPhysics.Frame(
                noise: 1, alignment: 1, slimeSeconds: 3, slime: 1, cells: 1, gravity: 1)
            try step(renderer, 300, features: FlockRendererTests.loud)
            let centers = renderer.orbs.orbs.map(\.position)
            return try positions(renderer).filter { point in
                centers.contains { simd_length(point - $0) < 0.3 }
            }.count
        }
        let free = try nearOrb(0)
        let bound = try nearOrb(1)
        #expect(bound > free + free / 10, "\(bound) near an orb against \(free)")
    }

    @Test func speciesGatherEachOfTheirOwn() throws {
        // Three species that hold to their own: the flock splits into three clumps that each
        // hold one species, so a cell's species are more alike than the flock's.
        func purity(_ life: Double) throws -> Float {
            let renderer = try renderer(particles: 32768) {
                $0[.speciesLife] = life
                $0[.speciesBands] = 0
            }
            try step(renderer, 400)
            let positions = try renderer.readPositions()
            var cells: [SIMD3<Int>: [Int]] = [:]
            for point in positions {
                let key = SIMD3(Int(point.x * 8), Int(point.y * 8), Int(point.z * 8))
                let species = Int(Float(point.w * 3571).truncatingRemainder(dividingBy: 1) * 3)
                cells[key, default: [0, 0, 0]][min(species, 2)] += 1
            }
            var share: Float = 0
            var total: Float = 0
            for counts in cells.values {
                let sum = Float(counts.reduce(0, +))
                share += Float(counts.max()!)
                total += sum
            }
            return share / total
        }
        let mixed = try purity(0)
        let sorted = try purity(1)
        #expect(sorted > mixed + 0.05, "\(sorted) against \(mixed)")
    }

    @Test func activeSpeciesTakeDistinctTintsWhileOffChangesNothing() throws {
        func speciesMeans(life: Double) throws -> [SIMD3<Float>] {
            let renderer = try renderer(particles: 8192) {
                $0[.speciesLife] = life
                $0[.speciesBands] = 0
                $0[.palette] = Double(Palette.allCases.firstIndex(of: .hues)!)
                $0[.saturation] = 1
            }
            try step(renderer, 4)
            let positions = try renderer.readPositions()
            let lights = try renderer.readLights()
            var sums = [SIMD3<Float>](repeating: .zero, count: 3)
            var counts = [Float](repeating: 0, count: 3)
            for (point, light) in zip(positions, lights) {
                let species = min(
                    Int(Float(point.w * 3571).truncatingRemainder(dividingBy: 1) * 3), 2)
                sums[species] += SIMD3(light.x, light.y, light.z)
                counts[species] += 1
            }
            return zip(sums, counts).map { $0 / max($1, 1) }
        }
        let off = try speciesMeans(life: 0)
        let on = try speciesMeans(life: 1)
        func norm(_ c: SIMD3<Float>) -> SIMD3<Float> { c / max(c.max(), 1e-5) }
        let offSpread =
            simd_distance(norm(off[0]), norm(off[1]))
            + simd_distance(norm(off[1]), norm(off[2]))
        let onSpread =
            simd_distance(norm(on[0]), norm(on[1]))
            + simd_distance(norm(on[1]), norm(on[2]))
        #expect(offSpread < 0.15, "no species tint at 0: \(off)")
        #expect(onSpread > offSpread + 0.3, "distinct tints when active: \(on) vs \(off)")
    }

    // MARK: Waves

    /// A kick's onset excites the grid around its orb; with the waves off nothing is made.
    @Test func aKickExcitesTheGridAroundItsOrbAndTheFrontSpreads() throws {
        let renderer = try renderer(particles: 65536) {
            $0[.excitationWaves] = 1
            $0[.spread] = 1
        }
        try step(renderer, 60)
        func peak() throws -> Float {
            let texture = try #require(renderer.swarmGrid.state)
            return try SwarmRendererTests.maxExcitation(of: texture, on: renderer)
        }
        let before = try peak()
        #expect(before < 0.05, "nothing is excited before a kick: \(before)")
        let kick = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.5, onsets: SIMD3(1, 0, 0), isTapped: true)
        let beat = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.5, onsets: .zero, isTapped: true)
        try step(renderer, 1, features: beat)
        try step(renderer, 1, features: kick)
        try step(renderer, 2, features: beat)
        let excited = try peak()
        #expect(excited > 0.5, "\(excited)")
    }

    @Test func cellsVaryInSpeedWithSpeedSpread() throws {
        func speedRatio(spread: Double, calm: Bool) throws -> Float {
            let renderer = try renderer(particles: 8192) {
                $0[.speedSpread] = spread
                $0[.topSpeed] = calm ? 0.12 : 0.45
                $0[.lowestSpeed] = calm ? 0.02 : 0.15
                $0[.softLimits] = 0
            }
            try step(renderer, 90, features: calm ? Self.quiet : FlockRendererTests.loud)
            let speeds = try renderer.readVelocities().map {
                simd_length(SIMD3($0.x, $0.y, $0.z))
            }.sorted()
            let p10 = speeds[speeds.count / 10]
            let p50 = speeds[speeds.count / 2]
            let p90 = speeds[speeds.count * 9 / 10]
            return (p90 - p10) / max(p50, 1e-5)
        }
        let calmBefore = try speedRatio(spread: 0, calm: true)
        let calmAfter = try speedRatio(spread: 1.2, calm: true)
        let hardBefore = try speedRatio(spread: 0, calm: false)
        let hardAfter = try speedRatio(spread: 0.5, calm: false)
        #expect(calmAfter > calmBefore + 0.3, "calm \(calmBefore) -> \(calmAfter)")
        #expect(hardAfter > hardBefore + 0.15, "hard \(hardBefore) -> \(hardAfter)")
    }

    @Test func pausesAcrossSeedsDoNotCollapseIntoClumps() throws {
        var clumped = 0
        var details: [String] = []
        for seed in UInt32(1)...20 {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: FlockEventsTests.fieldParticles
            )
            renderer.follow(
                track: VisualizedTrack(title: "Track \(seed)", artist: nil, genre: nil), seed: seed)
            // 2 seconds of active music, then 10 seconds paused/idle.
            try step(renderer, 120, features: FlockRendererTests.loud)
            try step(renderer, 600, features: Self.quiet)
            let counts = try renderer.readCounts()
            let kind = IdleSleep.restKind(for: seed)
            details.append(
                "\(seed):\(kind)(lit=\(String(format: "%.2f", counts.lit)),c=\(String(format: "%.2f", counts.contrast)))"
            )
            if counts.contrast > 1.55 { clumped += 1 }
        }
        #expect(
            clumped <= 6,
            "\(clumped) of 20 seeds collapsed into clumps: \(details.joined(separator: " "))")
    }

    @Test func swarmGridPassDoesNotClobberDensityGradient() throws {
        let made = try renderer(particles: FlockEventsTests.fieldParticles) {
            $0[.spread] = 1
            $0[.excitationWaves] = 0.4
        }
        try step(made, 600, features: Self.quiet)
        let counts = try made.readCounts()
        #expect(
            counts.lit > 0.5 && counts.occupancy > 0.6, "lit=\(counts.lit) occ=\(counts.occupancy)")
    }

    /// The largest excitation in the swarm state texture, its half floats read back.
    static func maxExcitation(of texture: MTLTexture, on renderer: FlockRenderer) throws -> Float {
        let bytesPerRow = texture.width * 8
        let length = bytesPerRow * texture.height
        let buffer = try #require(
            renderer.device.makeBuffer(length: length, options: .storageModeShared))
        let commands = try #require(renderer.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
            to: buffer, destinationOffset: 0, destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: bytesPerRow * texture.height)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let halves = buffer.contents().bindMemory(
            to: UInt16.self, capacity: texture.width * texture.height * 4)
        var largest: Float = 0
        for index in stride(from: 0, to: texture.width * texture.height * 4, by: 4) {
            largest = max(largest, Self.float(fromHalf: halves[index]))
        }
        return largest
    }

    /// A half float's bits as a float.
    static func float(fromHalf bits: UInt16) -> Float {
        let sign: Float = bits & 0x8000 == 0 ? 1 : -1
        let exponent = Int((bits >> 10) & 0x1F)
        let fraction = Float(bits & 0x3FF)
        if exponent == 0 { return sign * fraction / 1024 * pow(2, -14) }
        if exponent == 31 { return fraction == 0 ? sign * .infinity : .nan }
        return sign * (1 + fraction / 1024) * pow(2, Float(exponent - 15))
    }
}
