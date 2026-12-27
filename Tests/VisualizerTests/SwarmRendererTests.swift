import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

extension TuningValues {
    /// Turns the swarm's effects off, for the tests of what they don't change: the panel's
    /// values at work with nothing else moving the flock.
    mutating func silenceSwarm() {
        for tune in SwarmRendererTests.swarm { self[tune] = 0 }
        holdFlockLevers()
    }

    /// Density Drag and Flock Order at 0, as before they defaulted to 1 (ADR 0483), for a test
    /// of something else that moves the flock, measured alone.
    mutating func holdFlockLevers() {
        self[.densityDrag] = 0
        self[.flockOrder] = 0
    }

    /// Every lever that defaults to 1 since ADR 0483 at 0, for a test of another feature that
    /// they all touch, measured alone.
    mutating func holdNewLevers() {
        for lever in [
            Tune.flashTravel, .boundOutline, .swimmersJoin, .formVariety, .flockOrder,
            .densityDrag, .pulseAnswer, .acidRise, .swellAnswer, .spaceAnswer, .crashAnswer,
            .momentAnswer, .rhythmAnswer, .turnAnswer, .tomClapAnswer, .arcAnswer,
            .entranceAnswer, .riftPunch, .cellSplit, .cannon, .hardForms, .nearBreath,
            .filamentTear, .ikebana, .hardViews, .chainDetonation, .dropActs, .bassNotes,
            .turnHold, .fierceParts, .dropVerbs, .momentum, .catchRelease,
            .quietRest, .lineStrands, .swellStir, .wobbleRock, .shapeMemory,
            .leadLine, .loudLead, .dropRunUp, .slam, .collision, .snap, .flyby,
            .drawnWiring, .listeningAreas,
        ] {
            self[lever] = 0
        }
    }
}

/// The swarm's physics in the whole renderer (ADR 0259): what the weights do to the flock, and
/// that an effect at weight 0 makes and runs nothing.
@Suite(.largeStack) struct SwarmRendererTests {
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
        // The whole track's traits, which the gate was measured on (ADR 0461).
        made.tuning[.partShare] = 0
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

    /// A drop's shockwave and morph reach the uniforms through the renderer's director, on a
    /// generated map's drop at 10 s: the shockwave's ball snapped, its front travelling, its
    /// point drawn, and no burst scatter, where a compression's drop scatters the flock; the
    /// morph's dense form with no scatter, framed as a compression's mass is.
    @MainActor @Test(arguments: [DropMove.shockwave, .morph, .compress])
    func aDropsMoveReachesTheUniforms(_ move: DropMove) throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.trackSeed = 1
        renderer.songMap = SongStripViewTests.map(drops: [10])
        var drop: Double?
        var frames: [(since: Double, made: FlockUniforms, scatter: Float, framed: Float)] = []
        for index in 0..<(6 * 60) {
            let time = 7 + Double(index) / 60
            let kick = Float(exp(-time.truncatingRemainder(dividingBy: 0.5) / 0.1))
            renderer.songPosition = SongPosition(seconds: time, seeks: 0)
            let made = renderer.makeUniforms(
                LiveFeatures(
                    bands: SIMD16(repeating: 0.8), level: 0.9, onsets: SIMD3(kick, 0.5 * kick, 0.3),
                    isTapped: true),
                dt: Self.dt, headroom: 1, width: 64, height: 64)
            // The renderer makes its director on its first directed frame.
            renderer.director.dropMoves.forced = move
            if drop == nil, (renderer.direction?.burst ?? 0) > 0 { drop = time }
            if let drop {
                frames.append(
                    (
                        time - drop, made, renderer.events.scatter,
                        renderer.direction?.compression ?? 0
                    ))
            }
        }
        try #require(drop != nil && renderer.director.dropMoves.last == move)
        let beat = Double(renderer.director.clock.beatSeconds)
        func at(_ beats: Double) throws -> FlockUniforms {
            try #require(frames.first { $0.since >= beats * beat }).made
        }
        switch move {
        case .shockwave:
            #expect(frames.allSatisfy { $0.scatter == 0 }, "\(frames.map(\.scatter).max()!)")
            let half = try at(0.5)
            let one = try at(1)
            #expect(half.macro.x > 0.9 && half.macro.y == 6 && half.macroAt.w == 1, "\(half.macro)")
            #expect(
                abs(one.macro.z - 0.4) < 0.05 && (0...1).contains(one.macroAt.x), "\(one.macro)")
        case .morph:
            // No scatter, and the form framed on its reach: the camera no nearer than the
            // compression's fill of the measured mass, so outside it.
            #expect(frames.allSatisfy { $0.scatter == 0 }, "\(frames.map(\.scatter).max()!)")
            let formation = renderer.director.looks.look.formation
            #expect(DropMoves.dense.contains(formation), "\(formation)")
            let framed = try #require(frames.first { $0.since >= beat }).framed
            #expect(framed > 0.99, "\(framed)")
        default:
            #expect(frames.first!.scatter > 0)
        }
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

    /// With the director on, the swarm's uniforms are the values its markers show, and a
    /// calm part keeps its planets' pull (ADR 0259): more than a main part's.
    @Test func theSwarmUniformsAreTheMarkersAndACalmPartKeepsItsGravity() throws {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        made.follow(track: VisualizedTrack(title: "Haze", artist: nil, genre: "Ambient"), seed: 3)
        // The panel holds a field form, so the jitter's share doesn't hang on the look the
        // director picks.
        var tuning = TuningValues()
        tuning[.formation] = Double(Formation.allCases.firstIndex(of: .galaxy)!)
        // Flock Order sets the noise in the jitter's place (ADR 0469): held at 0 here.
        tuning.holdFlockLevers()
        made.tuning = tuning
        var shaping = AudioShaping()
        var made60: FlockUniforms?
        for frame in 0..<(60 * 30) {
            let features = shaping.features(
                live: DirectorTests.ambient(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 60)
            made60 = made.makeUniforms(features, dt: Self.dt, headroom: 1, width: 64, height: 64)
        }
        let uniforms = try #require(made60)
        let direction = try #require(made.direction)
        #expect(direction.swarm.mood == .calm)
        #expect(uniforms.orbit.x == direction.planetGravity)
        #expect(uniforms.wave.z == direction.slimeTrails)
        // A field form gives up the jitter by its share (ADR 0276), a share strictly between
        // none and all, so the jitter is checked and not two zeros.
        let share = uniforms.organicD.w
        #expect(
            share
                == FlockOrganicMotion.share(
                    direction.shapeOrganic, shapes: direction.look.shape.shapes))
        #expect(share > 0 && share < 1, "the field's share \(share)")
        #expect(uniforms.order.x == direction.swarmJitter * (1 - share))
        #expect(uniforms.cells.x == direction.cellEscape)
        #expect(uniforms.species.x == direction.speciesLife * FlockRenderer.speciesScale)
        let main = SwarmPhysics.Mood.main.target.gravity
        #expect(
            direction.planetGravity > Tune.planetGravity.initial * main,
            "calm gravity \(direction.planetGravity)")
    }

    // MARK: Jitter

    /// With every other force off, the noise moves each velocity in a step by its share of the
    /// top speed: two flocks that start alike, one with noise and one without, differ by it.
    @Test func theJitterMovesVelocitiesByAShareOfTheTopSpeed() throws {
        func velocities(_ jitter: Double) throws -> [SIMD4<Float>] {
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
            try step(renderer, 1)
            return try renderer.readVelocities()
        }
        func change(_ jitter: Double) throws -> Float {
            let changes = zip(try velocities(0), try velocities(jitter)).map {
                simd_length(SIMD3($1.x - $0.x, $1.y - $0.y, $1.z - $0.z))
            }
            return changes.reduce(0, +) / Float(changes.count)
        }
        #expect(try change(0) < 1e-6)
        let some = try change(1)
        // At 1: the noise's share of the top speed a second, a step of 1/60 s.
        let expected = FlockRenderer.noiseShare * Tune.topSpeed.initial * Self.dt
        #expect(abs(some - expected) < 0.3 * expected, "\(some) against \(expected)")
    }

    /// How aligned the flock is where it is: in each of 16³ cells holding a few particles,
    /// the length of their summed velocity over the sum of their speeds, weighted by count.
    static func polarisation(_ renderer: FlockRenderer) throws -> Float {
        let positions = try renderer.readPositions()
        let velocities = try renderer.readVelocities()
        let side = 16
        var sums = [SIMD3<Float>](repeating: .zero, count: side * side * side)
        var speeds = [Float](repeating: 0, count: sums.count)
        var counts = [Int](repeating: 0, count: sums.count)
        let half = FlockSpace.gridHalfWidth
        for (p, v) in zip(positions, velocities) {
            let cell = (SIMD3(p.x, p.y, p.z) / half + 1) / 2 * Float(side)
            let x = min(max(Int(cell.x), 0), side - 1)
            let y = min(max(Int(cell.y), 0), side - 1)
            let z = min(max(Int(cell.z), 0), side - 1)
            let index = (z * side + y) * side + x
            let velocity = SIMD3(v.x, v.y, v.z)
            sums[index] += velocity
            speeds[index] += simd_length(velocity)
            counts[index] += 1
        }
        var weighted: Float = 0
        var total = 0
        for index in sums.indices where counts[index] >= 4 && speeds[index] > 0 {
            weighted += Float(counts[index]) * simd_length(sums[index]) / speeds[index]
            total += counts[index]
        }
        return weighted / Float(max(total, 1))
    }

    /// The order against the noise (ADR 0259): the flock's polarisation falls through its
    /// transition as Swarm Jitter rises, with the default at its knee, and the moods order it,
    /// a build most and a breakdown least.
    @Test func theNoiseTipsTheFlockThroughItsTransition() throws {
        let asked = ProcessInfo.processInfo.environment["VISUALIZER_ORDER_PARTICLES"]
        let count = asked.flatMap { Int($0) } ?? 65536
        func order(jitter: Double, _ frame: SwarmPhysics.Frame = .neutral) throws -> Float {
            let made = try renderer(particles: count) { $0[.swarmJitter] = jitter }
            made.swarm = frame
            try step(made, 300, features: FlockRendererTests.loud)
            return try Self.polarisation(made)
        }
        let jitters = [0, 0.25, 0.5, 0.75, 1, 1.5, 2]
        let sweep = try jitters.map { try order(jitter: $0) }
        let line = zip(jitters, sweep).map { String(format: "%.2f:%.3f", $0, $1) }
        print("order sweep \(count): \(line.joined(separator: " "))")
        let jitter = Tune.swarmJitter.defaultValue
        let build = try order(jitter: jitter, SwarmPhysics.Mood.build.target)
        let main = try order(jitter: jitter, SwarmPhysics.Mood.main.target)
        let breakdown = try order(jitter: jitter, SwarmPhysics.Mood.breakdown.target)
        print(
            String(
                format: "order by mood: build %.3f main %.3f breakdown %.3f", build, main,
                breakdown))
        // Ordered with no noise, disordered at the most, and the default at the knee, about
        // half way, where the order falls fastest.
        #expect(sweep.first! > 0.9 && sweep.last! < 0.25, "\(line)")
        #expect(zip(sweep, sweep.dropFirst()).allSatisfy { $1 <= $0 + 0.01 }, "\(line)")
        let knee = sweep[jitters.firstIndex(of: jitter)!]
        let middle = (sweep.first! + sweep.last!) / 2
        #expect(abs(knee - middle) < 0.15, "default \(knee) against the middle \(middle)")
        #expect(build > main + 0.2 && main > breakdown + 0.2, "\(build) \(main) \(breakdown)")
    }

    /// Hard music's noise circles (ADR 0259): at the panel's default it takes the flock well
    /// away from order, as a wandering noise does, but the flock fills far less of the sphere,
    /// since each particle loops back to where it was instead of walking off.
    @Test func aCirclingNoiseDisordersTheFlockWithoutSpreadingIt() throws {
        func run(circling: Float) throws -> (order: Float, occupancy: Float) {
            let made = try renderer(particles: 32768) {
                $0[.swarmJitter] = Tune.swarmJitter.defaultValue
            }
            made.swarm.circling = circling
            try step(made, 240, features: FlockRendererTests.loud)
            return (try Self.polarisation(made), try made.readOccupancy())
        }
        let still = try renderer(particles: 32768)
        try step(still, 240, features: FlockRendererTests.loud)
        let none = (order: try Self.polarisation(still), occupancy: try still.readOccupancy())
        let wandering = try run(circling: 0)
        let circling = try run(circling: 1)
        print("circling: none \(none) wandering \(wandering) circling \(circling)")
        #expect(circling.order < none.order - 0.2, "\(circling) against \(none)")
        #expect(circling.occupancy < 0.6 * wandering.occupancy, "\(circling) against \(wandering)")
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
        // The lattice reaches to its far corner, its extent along each axis, and a small sphere
        // past it, and spreads the flock about as wide as it was.
        let extent = MacroEvents.latticeExtent
        let corner = extent * Float(3).squareRoot() + 0.25 * extent
        #expect(spread.farthest < corner + 0.1, "\(spread)")
        #expect(spread.farthest > extent * Float(3).squareRoot() * 0.9, "\(spread)")
        #expect(spread.mean > gathered.mean, "\(spread) against \(gathered)")
        #expect(spread.mean >= 0.8 * none.mean, "\(spread) against \(none)")
    }

    // MARK: Cells, slime, gravity and the species

    /// The seeded flock turned whole by `turn` about the sphere's center, so the same clumps
    /// fall on other cells of the grid: a seed of its own, for a test that averages over seeds.
    func turn(_ renderer: FlockRenderer, by turn: simd_quatf) throws {
        let length = renderer.particleCount * MemoryLayout<SIMD4<Float>>.stride
        let read = [
            try renderer.readPositions(), try renderer.readVelocities(),
            try renderer.readPreviousPositions(),
        ]
        let queue = try #require(renderer.device.makeCommandQueue())
        let commands = try #require(queue.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        // Kept until the blit has copied them.
        var turned: [MTLBuffer] = []
        for (values, buffer) in zip(
            read, [renderer.positions, renderer.velocities, renderer.previous])
        {
            let made = values.map { value -> SIMD4<Float> in
                let point = turn.act(SIMD3(value.x, value.y, value.z))
                return SIMD4(point, value.w)
            }
            let shared = try #require(
                made.withUnsafeBytes {
                    renderer.device.makeBuffer(
                        bytes: $0.baseAddress!, length: length, options: .storageModeShared)
                })
            turned.append(shared)
            blit.copy(from: shared, sourceOffset: 0, to: buffer, destinationOffset: 0, size: length)
        }
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
    }

    /// A cell past the settling density swims off and bursts: the density the particles see,
    /// which the seed's clumps keep high, falls once it does, and more of the sphere fills.
    /// The flock is chaotic: one seed's gain after 240 steps runs from 2.6% to 7.9%, and the
    /// last bits of a grid read move it by half a percent, so the gain asked is the mean over
    /// six seeds, the flock turned whole for each: 4.7 to 5.3% on the M1 and M5 Max.
    @Test func denseCellsEscapeAndBurstBackIntoTheField() throws {
        func seen(escape: Double, explode: Double, seed: Int = 0) throws -> (
            density: Float, occupancy: Float
        ) {
            let renderer = try renderer(particles: 65536) {
                $0[.cellEscape] = escape
                $0[.cellBranch] = escape
                $0[.cellExplode] = explode
                // A tight settling density, so the seed's clumps are past it.
                $0[.crowdDensity] = 1.3
            }
            if seed > 0 {
                // Axes spread over the sphere by the golden angle.
                let height = 1 - 2 * (Float(seed) + 0.5) / 6
                let around = Float(seed) * 2.399963
                let across = (1 - height * height).squareRoot()
                try turn(
                    renderer,
                    by: simd_quatf(
                        angle: Float(seed) * 0.9 + 0.4,
                        axis: SIMD3(across * cos(around), across * sin(around), height)))
            }
            try step(renderer, 240)
            let density = try renderer.readVelocities().map(\.w)
            return (density.reduce(0, +) / Float(density.count), try renderer.readOccupancy())
        }
        var stills: [(density: Float, occupancy: Float)] = []
        var boths: [(density: Float, occupancy: Float)] = []
        for seed in 0..<6 {
            stills.append(try seen(escape: 0, explode: 0, seed: seed))
            boths.append(try seen(escape: 1, explode: 1, seed: seed))
        }
        let gain = zip(boths, stills).map { $0.occupancy / $1.occupancy - 1 }.reduce(0, +) / 6
        let thinned = zip(boths, stills).map { $0.density / $1.density }.reduce(0, +) / 6
        #expect(thinned < 0.95, "\(boths) against \(stills)")
        #expect(gain > 0.03, "\(boths) against \(stills)")
        // Each alone does something too, and a burst alone needs no escape.
        let swum = try seen(escape: 1, explode: 0)
        let burst = try seen(escape: 0, explode: 1)
        let still = stills[0]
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

    /// Twenty seeds' rests, each on a renderer of its own after 2 s of music, mostly don't
    /// collapse into clumps. A soak test: 5 s on a quiet machine, most of it the director's
    /// steps, and fewer seeds or particles would loosen the bound across the five rest kinds or
    /// change the contrast it reads (ADR 0272).
    @Test(.soak) func pausesAcrossSeedsDoNotCollapseIntoClumps() throws {
        var clumped = 0
        var details: [String] = []
        for seed in UInt32(1)...20 {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: FlockEventsTests.fieldParticles
            )
            // The only test left with A cast for each track on (the exception, flagged): the
            // clumps' rest keeps the look, and off the cast the four seeds
            // of that rest land on waveTerrain (9, 11), the vortex (15) and the field (19),
            // which hold no shape and clump (contrast 1.75 to 2.22), where the cast's shapes
            // (the torus, sheets, the helix) hold at 1.16 to 1.46: 8 of 20 clump off, 5 to 9 on.
            // Whether the clumps' rest should keep a loose look is the owner's.
            renderer.tuning[.trackCast] = 1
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
            clumped <= 9,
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
