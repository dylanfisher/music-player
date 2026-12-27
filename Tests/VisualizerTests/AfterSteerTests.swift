import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The passes after the steer as one kernel (ADR 0526) do what they do one by one, and run one
/// by one where the kernel can't be built.
@Suite(.serialized, .largeStack) struct AfterSteerTests {
    static let every = AfterSteer(AfterSteer.passes.map(\.pass)).subtracting(.growth)
    /// One staged impact runs at a time (ADR 0566).
    static let stagedPasses: [(kind: StagedImpact.Kind, off: AfterSteer)] = [
        (.collision, [.snap, .flyby]), (.snap, [.collision, .flyby]),
        (.flyby, [.collision, .snap]),
    ]

    /// A flock in loud music with swimmers among the rings, every pass after the steer on: a
    /// crash's shell, a rift, a body part way divided, a cannon, two faces, a chain
    /// of detonations, a drop's act, a bass note, a push on the areas
    /// that hear it and a region caught. With `grows`, a composition's body
    /// grows in place of the outline's pull.
    static func flock(
        _ pipelines: FlockPipelines? = nil, grows: Bool = false,
        staging: StagedImpact.Kind = .collision
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 16384, pipelines: pipelines)
        made.tuning[.director] = 1
        made.tuning[.swimmers] = 1
        made.tuning[.formVariety] = 1
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        var cut = CellSplit.Cut()
        (cut.way, cut.width, cut.open) = (SIMD3(1, 0, 0), CellSplit.widths.lowerBound, 0.5)
        var cannon = Cannon.Frame()
        (cannon.amount, cannon.voice, cannon.fire) = (1, 1, 1)
        cannon.draw = Cannon.Draw(
            shaft: Cannon.shafts.lowerBound, wall: Cannon.walls.lowerBound,
            breech: Cannon.breeches.lowerBound, mouth: Cannon.mouths.upperBound,
            stream: Cannon.streams.upperBound, sense: -1, seed: 5, swimmers: 0.3)
        var forms = HardForms.Frame()
        (forms.amount, forms.shake, forms.shakes, forms.seed) = (1, 1, 1, 7)
        forms.faces = [Float(0), 0.3].map {
            HardForms.Face(
                corner: SIMD3(repeating: -$0), size: [1, 1], hardEnd: $0 > 0, fill: 1)
        }
        var chain = Detonation.Frame()
        (chain.isAlive, chain.starts, chain.runs, chain.spreads) = (true, true, true, true)
        (chain.hit, chain.heat, chain.force, chain.strength, chain.seed) = (1, 1, 1, 1, 9)
        var act = DropActs.Frame()
        (act.amount, act.before, act.act, act.seed) = (0.8, 0.8, .stretch, 11)
        (act.lobes, act.quick) = (11, 0.6)
        var bass = BassNotes.Frame()
        (bass.lumps[0].place, bass.lumps[0].radius) = ([0.5, 0, 0.2], 0.5)
        (bass.lumps[0].push, bass.lumps[0].before, bass.lumps[0].seed) = (1, 0.8, 9)
        bass.lumps[0].quick = 0.6
        var lead = LeadPart.Frame()
        (lead.hold, lead.before, lead.share, lead.width) = (0.9, 0.7, 0.9, 0.6)
        (lead.root, lead.length, lead.seed) = (SIMD3(0.4, 0, 0), 0.8, 9)
        lead.strands = 5
        lead.holds = SIMD8(0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2)
        lead.homes = SIMD8(repeating: 0.3)
        lead.speeds = SIMD8(repeating: 0.8)
        lead.lifts = SIMD8(1, 0.9, 0.6, 0.4, 0.1, -0.1, -0.3, -0.5)
        var random = SeededRandom(seed: 3)
        var slam = Slam()
        slam.start(1, random: &random)
        for _ in 0..<20 { slam.step(lever: 1, dt: 1 / 60) }
        var staged = StagedImpact()
        staged.start(staging, size: 1, lead: 1, random: &random)
        for _ in 0..<70 { staged.step(lever: 1, dt: 1 / 60) }
        var caught = CatchRelease.Frame()
        (caught.amount, caught.least, caught.movers) = (0.9, 0.1, 0.2)
        var spin = MomentumFrame()
        (spin.spin, spin.before, spin.slip, spin.seed) = (1.2, 1.2, 0.6, 5)
        var sound = SwellSoundFrame()
        (sound.rock, sound.rocked, sound.rate, sound.phase) = (0.8, 0.8, 2.4, 1)
        (sound.stir, sound.stirred, sound.fine, sound.seed) = (0.8, 0.8, 0.5, 7)
        var memory = ShapeMemoryFrame()
        for (index, kind) in [ShapeMemoryFrame.Kind.dent, .tear, .piece].enumerated() {
            memory.marks[index].kind = kind
            memory.marks[index].place = [0.3 - 0.3 * Float(index), 0.2, 0]
            (memory.marks[index].radius, memory.marks[index].seed) = (0.5, Float(index + 3))
            (memory.marks[index].depth, memory.marks[index].before) = (0.9, 0.9)
        }
        var listening = Listening.Frame()
        listening.weight = 1
        listening.pushes = [Listening.Push(.drums, at: [0.3, 0, 0.2], size: 0.5)]
        (listening.pushes[0].since, listening.pushes[0].pushed) = (0.08, 0.03)
        // What is out in the larger world the merged kernel leaves alone and the passes one by one
        // don't (ADR 0573).
        made.tuning[.largerWorld] = 0
        made.directing = {
            [bass, lead, spin, caught, sound, memory, slam, staged, listening] direction in
            // Its own growth would take the outline's place (ADR 0614).
            direction.body.free = FreeGrowth.Frame()
            direction.staged = staged.frame
            (direction.pigments.amount, direction.pigments.rate) = (1, 3)
            direction.slam = slam.frame
            direction.shapeMemory = memory
            direction.momentum = spin
            direction.swellSound = sound
            direction.detonation = chain
            direction.dropAct = act
            direction.bassNotes = bass
            direction.listening = listening
            direction.leadPart = lead
            direction.catching = caught
            direction.cellSplit = CellSplit.Frame(amount: 1, cuts: [cut], sorted: 0.3, seed: 5)
            direction.cannon = cannon
            direction.hardForms = forms
        }
        made.steerUniforms = { u in
            u.release.z = 0.6
            (u.riftPunch.x, u.riftPunch.y) = (1, 4)
            // A swell of a piano alone, a tenth of a second old (ADR 0593).
            (u.riftPunch.w, u.notes.0, u.noteAnswers.x) = (1, SIMD4(0.2, 0.1, 0, 24), 4.1)
            (u.rifts.0, u.rifts.1) = (SIMD4(0.2, 0, 0, 2), SIMD4(0, 1, 0, 0.5))
            (u.rifts.2, u.rifts.3) = (SIMD4(0.1, 0, 0, 0), SIMD4(0.3, 3, 0.8, 0))
            (u.outline, u.outlineShape) = (SIMD4(0, 1, 0, 1), SIMD4(0.4, 0.2, 0, 0))
            if grows {
                u.strands.3 = SIMD4(0.3, 0, 0, 0.6)
                u.strands.4 = SIMD4(1, 2, 3, 1.4)
                u.strands.5 = SIMD4(0, -0.1, 0, 1)
            }
            u.lines.y = 1
            (u.form.y, u.form.z) = (max(u.form.y, 0.5), max(u.form.z, 1))
            (u.oneBody.x, u.shapeLight.w) = (1, 1)
            // A flash that finds its cell on one step and is lit on the next, every half second.
            let step = Int((u.motion.w * 60).rounded()) % 30
            let stage: Float = step == 5 ? FlockSpace.sphereRadius : step == 6 ? -8 : 0
            u.flash = SIMD4(1, FlashField.cellsPerSecond, stage, 1)
            u.flashOrigin = SIMD4(0, 0, 0, step == 5 ? 1 : 0)
        }
        // Its own first step makes them, after that step's passes are chosen.
        _ = made.sorter.marks.make(.hearing)
        return made
    }

    static func step(_ made: FlockRenderer, _ frames: Range<Int>) throws {
        var shaping = AudioShaping()
        for frame in frames {
            let commands = try #require(made.makeCommandBuffer())
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 60), mode: .live,
                smoothingSeconds: made.tuning[.audioSmoothing], dt: 1.0 / 60)
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
    }

    /// How far a step's particles may be apart by the compiler's sharing of the passes'
    /// arithmetic (ADR 0569): in place, in speed, and in units of the lights' last place.
    static let sharing: (place: Float, speed: Float, light: Float) = (1e-6, 1e-4, 2)

    /// How far apart the particles of two flocks are, but for two: one midway between two strands goes
    /// to the other by its last bit.
    static func apart(_ one: [SIMD4<Float>], _ other: [SIMD4<Float>]) -> Float {
        let gaps = zip(one, other).map { simd_length($0 - $1) }.sorted()
        return gaps[gaps.count - 3]
    }

    /// Two flocks alike to the bit after `frames` steps with the passes one by one, then a step
    /// each way, alike to `sharing`. Fails if the kernel leaves out a pass, runs two the other way round or takes
    /// one's place or speed from before another.
    @Test(arguments: [(30, false), (90, false), (60, true)])
    func oneKernelStepsAsThePassesOneByOne(_ frames: Int, grows: Bool) throws {
        let staged = Self.stagedPasses[frames == 30 ? 0 : grows ? 2 : 1]
        let made = try (0..<2).map { _ in try Self.flock(grows: grows, staging: staged.kind) }
        for flock in made {
            flock.afterSteer.isOff = true
            try Self.step(flock, 0..<frames)
        }
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[1].afterSteer.isOff = false
        let wanted = Self.every.subtracting(staged.off)
            .subtracting(grows ? .outline : []).union(grows ? .growth : [])
        let deadline = Date() + 60
        for part in [wanted.ahead, wanted.subtracting(wanted.ahead)] {
            while made[1].pipelines.afterSteer.pipeline(part) == nil, Date() < deadline {
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
        for flock in made { try Self.step(flock, frames..<(frames + 1)) }
        var u = try #require(made[1].lastStep)
        made[1].steerUniforms?(&u)
        #expect(made[1].passesAfterSteer(u) == wanted)
        #expect(
            made[1].afterSteer.rest.pipeline != nil && made[1].afterSteer.ahead.pipeline != nil
                && made[0].afterSteer.rest.pipeline == nil)
        let positions = Self.apart(try made[0].readPositions(), try made[1].readPositions())
        let velocities = Self.apart(try made[0].readVelocities(), try made[1].readVelocities())
        let lights = OrganicShapeTests.lightPlaces(
            try made[0].readLights(), try made[1].readLights())
        let apart = "positions \(positions), velocities \(velocities), lights \(lights) units"
        #expect(
            positions <= Self.sharing.place && velocities <= Self.sharing.speed
                && lights <= Self.sharing.light, "\(apart)")
    }

    /// A pass steps the same to `sharing` whichever others share its kernel: the formations' light,
    /// which moves nothing, in or out of a set with every other pass, for a step from the same
    /// flock. Fails if a pass reads what another leaves in the kernel.
    @Test func aPassRoundsTheSameInEverySet() throws {
        let made = [try Self.flock(), try Self.flock()]
        let lit = made[1].steerUniforms
        for flock in made { try Self.step(flock, 0..<59) }
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[1].steerUniforms = { u in
            lit?(&u)
            u.shapeLight.w = 0
        }
        for flock in made { try Self.step(flock, 59..<60) }
        let positions = OrganicShapeTests.farthest(
            try made[0].readPositions(), try made[1].readPositions())
        let velocities = OrganicShapeTests.farthest(
            try made[0].readVelocities(), try made[1].readVelocities())
        #expect(
            positions <= Self.sharing.place && velocities <= Self.sharing.speed,
            "positions \(positions), velocities \(velocities)")
        #expect(try made[0].readLights() != made[1].readLights())
    }

    /// Where the kernel can't be built, it is asked for once and the passes go on one by one,
    /// to the bit as with it never asked for. Fails if a failure drops a pass.
    @Test func aKernelThatFailsLeavesThePassesOneByOne() throws {
        let failure = VisualizerError(description: "not on this GPU")
        let asked = Asked()
        let pipelines = try FlockPipelines(
            device: FlockRenderer.systemDevice(),
            steers: .alongside { _, _, _ in { _, done in done(.failure(failure)) } },
            afterSteer: { _, done in
                asked.add()
                done(.failure(failure))
            })
        let made = [try Self.flock(pipelines), try Self.flock(pipelines)]
        made[0].afterSteer.isOff = true
        for flock in made {
            // Its lean kernels compile alongside, and round otherwise from the frame they come in.
            flock.steerKernel = { pipelines, u in pipelines.steerOrPlain(for: u) }
            try Self.step(flock, 0..<30)
        }
        // One ask for each of the two kernels.
        #expect(asked.count == 2)
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// How many compiles were asked for. `lock` guards the count.
    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var asked = 0
        var count: Int { lock.withLock { asked } }
        func add() { lock.withLock { asked += 1 } }
    }
}
