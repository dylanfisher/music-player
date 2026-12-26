import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flock stays finite and in the picture through a mingle's tail with the newest forces
/// out together (peakgabber 4:58, "visualizer just went black": the density grid held nothing
/// for seconds, the state a mingle from a torus at share 0.99, escape strands and edge
/// patches out on loud music).
@Suite(.serialized, .largeStack) struct FlockStaysFiniteTests {
    /// The flock after `seconds` of the generated hard music with the director on, a mingle
    /// from a torus held at `share`, the escape field at weight 1 reaching `reach` body radii
    /// with `strands` of the ways over its threshold, and Edge Patches on: its particles'
    /// positions, velocities and lights, and the occupancy counted last. With `split`, the
    /// body is also part way through dividing (ADR 0509), and with `cannon`, a stream runs down
    /// an axis through it (ADR 0511) from halfway, once particles are far out.
    /// No particle may be lost on the way with either, though
    /// `FiniteFlock` would put it back.
    static func run(
        seed: UInt32, reach: Float, strands: Float, share: Float = 0.99, seconds: Int = 60,
        hiccups: Bool = false, split: CellSplit.Frame? = nil,
        cannon: Cannon.Frame? = nil, hardForms: HardForms.Frame? = nil
    ) throws -> (
        positions: [SIMD4<Float>], velocities: [SIMD4<Float>], lights: [SIMD4<Float>],
        occupancy: Float
    ) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 16384)
        renderer.tuning[.director] = 1
        renderer.tuning[.edgePatches] = 1
        var from = Look.start
        from.formation = .torus
        var frame = 0
        renderer.directing = { direction in
            direction.escapeStrands = EscapeStrands.Frame(
                weight: 1, side: SIMD3(1, 0, 0), share: strands, reach: reach, scale: 4,
                drift: SIMD3(Float(frame) / 600, 0, 0), seed: Float(seed))
            if let split { direction.cellSplit = split }
            if let cannon, frame >= seconds * 30 { direction.cannon = cannon }
            if let hardForms { direction.hardForms = hardForms }
            direction.edgePatches = 0.33
            direction.edgePatchSeed = seed
            direction.mingle = .between(
                .of(from), .of(.start), share: share, loud: 0.5,
                turns: Float(frame % 600) / 600,
                values: LookMingle.Values(bars: 8, sideBars: 4, loosest: 0.4, edge: 0.19))
        }
        var shaping = AudioShaping()
        for batch in 0..<(seconds * 2) {
            if cannon != nil, batch == seconds {
                let far = try renderer.readPositions().contains {
                    simd_length(SIMD3($0.x, $0.y, $0.z)) > 3
                }
                #expect(far, "none far out as the cannon starts")
            }
            try autoreleasepool {
                let commands = try #require(renderer.makeCommandBuffer())
                for _ in 0..<30 {
                    let features = shaping.features(
                        live: DirectorTests.hard(Double(frame) / 60), mode: .live,
                        smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1.0 / 60)
                    // A stall, as a screen change or a long frame makes: a step of half a
                    // second and one of none.
                    let dt: Float =
                        hiccups && frame % 600 == 300
                        ? 0.5 : hiccups && frame % 600 == 301 ? 0 : 1.0 / 60
                    renderer.encodeStep(features: features, dt: dt, on: commands)
                    frame += 1
                }
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        if split != nil { #expect(renderer.splitsBody) }
        if cannon != nil {
            #expect(CannonShaders.runs(renderer.direction?.cannon, try #require(renderer.lastStep)))
        }
        if split != nil || cannon != nil || hardForms != nil {
            #expect(renderer.splat.finite.count == 0)
        }
        return (
            try renderer.readPositions(), try renderer.readVelocities(), try renderer.readLights(),
            try renderer.readOccupancy()
        )
    }

    /// Fails if any particle is non-finite or the grid holds nothing at the end.
    @Test(arguments: [
        (UInt32(1), Float(6), Float(0.2), false), (7, 6, 0.05, false), (3, 2, 0.08, false),
        (11, 6, 0.4, false), (5, 6, 0.2, true),
    ])
    func theFlockStaysFiniteThroughAMinglesTail(
        seed: UInt32, reach: Float, strands: Float, hiccups: Bool
    ) throws {
        let end = try Self.run(seed: seed, reach: reach, strands: strands, hiccups: hiccups)
        let bad = end.positions.indices.filter {
            !(end.positions[$0].allFinite && end.velocities[$0].allFinite)
        }
        #expect(bad.isEmpty, "\(bad.count) of \(end.positions.count) particles not finite")
        #expect(end.occupancy > 0, "occupancy \(end.occupancy)")
    }

    /// The same with a cannon at its narrowest, a drop's plume and slugs at full, the swimmers
    /// through it and particles six radii out. Fails if a term of the cannon's pass overflows
    /// far from the axis or past the mouth.
    @Test func theFlockStaysFiniteThroughACannon() throws {
        var cannon = Cannon.Frame()
        (cannon.amount, cannon.voice, cannon.fire, cannon.released) = (1, 1, 1, 0.3)
        cannon.draw = Cannon.Draw(
            shaft: Cannon.shafts.lowerBound, wall: Cannon.walls.lowerBound,
            breech: Cannon.breeches.lowerBound, mouth: Cannon.mouths.upperBound,
            stream: Cannon.streams.upperBound, sense: -1, seed: 65_535, swimmers: 0.3)
        cannon.slugs = [0.3, 0.5, 0.7].map { Cannon.Slug(along: $0, size: 1) }
        let end = try Self.run(seed: 7, reach: 6, strands: 0.2, seconds: 20, cannon: cannon)
        #expect(
            end.positions.allSatisfy(\.allFinite) && end.velocities.allSatisfy(\.allFinite)
                && end.lights.allSatisfy(\.allFinite))
        #expect(end.occupancy > 0, "occupancy \(end.occupancy)")
    }

    /// The same among five faces standing whole, one of no size and one hardly filled, under a
    /// kick's full shake. Fails if a term of the hard forms' pass divides by a face's size.
    @Test func theFlockStaysFiniteAmongHardForms() throws {
        var forms = HardForms.Frame()
        (forms.amount, forms.clock, forms.shake, forms.shakes) = (1, 1e4, 1, 100_000)
        forms.seed = 65_535
        let sizes: [SIMD2<Float>] = [[1.15, 1.15], [0, 0], [0.45, 1.15], [1.15, 0.45], [1, 1]]
        forms.faces = sizes.enumerated().map { index, size in
            HardForms.Face(
                corner: SIMD3(repeating: -0.2 * Float(index)), size: size,
                hardEnd: index % 2 == 0, fill: index == 4 ? 0.12 : 1)
        }
        let end = try Self.run(seed: 7, reach: 6, strands: 0.2, seconds: 20, hardForms: forms)
        #expect(
            end.positions.allSatisfy(\.allFinite) && end.velocities.allSatisfy(\.allFinite)
                && end.lights.allSatisfy(\.allFinite))
        #expect(end.occupancy > 0, "occupancy \(end.occupancy)")
    }

    /// One step whose time has no number loses every particle, and the grid is empty at the
    /// next; the flock is back in it the step after, near where it was, and counted, whether or
    /// not a step sorted in between. Fails without the pass that puts them back
    /// (`FiniteFlock`): no particle is ever finite again, a picture black for good.
    @Test func aLostFlockIsBackAStepLater() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 16384)
        func step(losing: Bool = false) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            var uniforms = renderer.makeUniforms(
                FlockRendererTests.quiet, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            // The seconds taken off the way a particle moves (`HalfSteer`), its speed left whole.
            if losing { uniforms.dense.z = .nan }
            renderer.encodeStep(&uniforms, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        for _ in 0..<30 { try step() }
        let before = try renderer.readOccupancy()
        #expect(renderer.splat.finite.count == 0)
        for lost in 1...12 {
            try step(losing: true)
            #expect(try renderer.readPositions().allSatisfy { !$0.x.isFinite })
            try step()
            try step()
            #expect(renderer.splat.finite.count == lost * 16384)
            #expect(try renderer.readPositions().allSatisfy(\.allFinite))
            #expect(try renderer.readVelocities().allSatisfy(\.allFinite))
            #expect(try renderer.readLights().allSatisfy(\.allFinite))
            let occupancy = try renderer.readOccupancy()
            #expect(occupancy > 0.7 * before, "\(occupancy) of \(before)")
        }
    }

    /// One particle lost outside the splat's sample is back, and counted once, by the time every
    /// slice has been sorted (ADR 0611). Fails if the slices move it on as it is.
    @Test func aParticleLostOutsideTheSampleIsBackAfterTheSlices() throws {
        let made = try HalfSteerTests.flock()
        // So sparse a sample that no slice's move puts the particle in it by chance.
        made.splatThinning = 512
        try HalfSteerTests.step(made, 0..<40)
        #expect(made.sortsInSlices && made.splat.finite.count == 0)
        let device = made.device
        let nowhere = try #require(
            device.makeBuffer(
                bytes: [SIMD4<Float>(repeating: .nan)], length: 16, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        // Its place alone, not the number beside it.
        blit.copy(
            from: nowhere, sourceOffset: 0, to: made.positions, destinationOffset: 33 * 16, size: 12
        )
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        try HalfSteerTests.step(made, 40..<80)
        #expect(made.splat.finite.count == 1)
        #expect(try made.readPositions().allSatisfy(\.allFinite))
        #expect(try made.readVelocities().allSatisfy(\.allFinite))
    }

    /// A loss is named: the lane that had no number, by its field, and what it was before; and
    /// with every lane finite, none. Fails without the steps kept for it (`LostSteps`).
    @Test func aLostStepsLaneIsNamed() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 4096)
        func step(kick: Float? = nil, orb: Bool = false) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            var uniforms = renderer.makeUniforms(
                FlockRendererTests.quiet, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            if let kick { uniforms.kick.y = kick }
            if orb { renderer.orbs.setScreen(1, SIMD3(.infinity, 0, 0)) }
            renderer.encodeStep(&uniforms, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        for _ in 0..<12 { try step() }
        #expect(renderer.splat.finite.steps.notFinite() == [])
        try step(kick: .nan)
        try step()
        let kicked = renderer.splat.finite.steps.notFinite()
        #expect(kicked.count == 1, "\(kicked)")
        #expect(kicked.first?.hasPrefix("kick.y nan 2 steps back, last finite 0.0") == true)
        for _ in 0..<12 { try step() }
        #expect(renderer.splat.finite.steps.notFinite() == [])
        try step(orb: true)
        let orbed = renderer.splat.finite.steps.notFinite()
        #expect(
            orbed.contains { $0.hasPrefix("orbBuffer.1.screen.x inf 1 steps back") }, "\(orbed)")
    }

    /// The same while a body divides, its cuts at their least width and part way open, with
    /// particles six radii out beside them. Fails if a term of the split's pass overflows far
    /// from a cut, as a fast `tanh` of the distance over the width did. And through a drop's cut,
    /// whose forces are many times as hard.
    @Test(arguments: [0, CellSplit.strikes.lands]) func theFlockStaysFiniteThroughASplit(
        strike: Float
    ) throws {
        var first = CellSplit.Cut()
        first.way = SIMD3(1, 0, 0)
        first.offset = CellSplit.offsets.lowerBound
        first.width = CellSplit.widths.lowerBound
        first.open = 0.3
        var second = first
        second.way = SIMD3(0, 1, 0)
        (second.parent, second.side, second.dissolves) = (0, -1, true)
        var split = CellSplit.Frame(amount: 1, cuts: [first, second], sorted: 0.3, seed: 5)
        split.strike = strike
        let end = try Self.run(
            seed: 7, reach: 6, strands: 0.2, seconds: 20, split: split)
        let bad = end.positions.indices.filter {
            !(end.positions[$0].allFinite && end.velocities[$0].allFinite
                && end.lights[$0].allFinite)
        }
        #expect(bad.isEmpty, "\(bad.count) of \(end.positions.count) particles not finite")
        #expect(end.occupancy > 0, "occupancy \(end.occupancy)")
        #expect(
            end.positions.contains { simd_length(SIMD3($0.x, $0.y, $0.z)) > 3 }, "none far out")
    }
}

extension SIMD4 where Scalar == Float {
    fileprivate var allFinite: Bool { x.isFinite && y.isFinite && z.isFinite && w.isFinite }
}
