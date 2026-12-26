import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The steer kernels without the code of a frame's idle features (ADR 0505).
@Suite(.largeStack) struct LeanSteerTests {
    /// Two flocks at the panel's defaults over hard music, one on the kernels the frames pick
    /// and one held to the whole ones, stay the same to the bit, so a switch between them
    /// can't show. Fails if a lean kernel leaves out code a frame runs, or if leaving it out
    /// moves the compiler's rounding, as the hat's and a macro-event's code did.
    @Test(arguments: [
        Formation.director, .sphere, .cells, .tunnel, .fountain, .waveTerrain,
    ])
    func aLeanKernelStepsAsTheWholeOne(_ formation: Formation) throws {
        let made = try (0..<2).map { _ in
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4_096)
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            return made
        }
        var lean = 0
        made[0].steerKernel = { pipelines, u in
            if Self.leanIsReady(pipelines, u) { lean += 1 }
            return nil
        }
        made[1].steerKernel = { pipelines, u in pipelines.steerOrPlain(for: u) }
        var shaping = [AudioShaping(), AudioShaping()]
        for frame in 0..<300 {
            for (index, renderer) in made.enumerated() {
                let features = shaping[index].features(
                    live: DirectorTests.hard(Double(frame) / 60), mode: .live,
                    smoothingSeconds: 0, dt: 1.0 / 60)
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        #expect(lean > 100)
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// Frames with a snare, a snare's part, notes, a hat, a kick and a wide mix at once step the
    /// same on the lean kernels as on the whole ones, to the bit: the flocks above meet no
    /// notes. Each frame waits for its own lean kernel. Fails as they do.
    @Test(arguments: [Formation.sphere, .cells, .fountain, .waveTerrain])
    func aBusyFrameStepsLeanAsWhole(_ formation: Formation) throws {
        var lean = 0
        let ours = try OrganicShapeTests.heard(formation, music: "hard", frames: 120) {
            $0.steerUniforms = Self.busy
            $0.steerKernel = { pipelines, u in
                if Self.leanIsReady(pipelines, u) { lean += 1 }
                return nil
            }
        }
        let whole = try OrganicShapeTests.heard(formation, music: "hard", frames: 120) {
            $0.steerUniforms = Self.busy
            $0.steerKernel = { pipelines, u in pipelines.steerOrPlain(for: u) }
        }
        #expect(lean > 100, "\(lean) lean frames of 120")
        #expect(try ours.readPositions() == whole.readPositions())
        #expect(try ours.readVelocities() == whole.readVelocities())
        #expect(try ours.readLights() == whole.readLights())
    }

    /// The perf lane's busy frame, its snare taken by a side of the body in a wide mix.
    @Sendable static func busy(_ u: inout FlockUniforms) {
        FlockPerfLane.busy(&u)
        u.snarePart = SnarePartMask.lane(SnareParts.Part(kind: .side, share: 0.5))
        u.stereoSide = SIMD4(1, 0, 0, 0.3)
        u.stereoLight = SIMD4(0.2, 0.4, 0.5, -0.5)
    }

    /// The columns, the rings, the lattice and the sheets, up under the director through hard music, step on
    /// the lean kernels as on the whole ones, to the compiler's rounding: one step on each from
    /// the same particles, at four moments. Fails if a lean kernel leaves out code a frame runs.
    @Test(arguments: [Formation.columns, .rings, .lattice, .sheets])
    func theOlderFormsStepLeanAsWhole(_ formation: Formation) throws {
        for frames in [90, 140, 190, 240] {
            var (lean, step) = (0, 0)
            let ours = try OrganicShapeTests.heard(formation, music: "hard", frames: frames) {
                $0.steerKernel = { pipelines, u in
                    step += 1
                    guard step == frames else { return pipelines.steerOrPlain(for: u) }
                    if u.form != .zero, Self.leanIsReady(pipelines, u) { lean += 1 }
                    return nil
                }
            }
            let whole = try OrganicShapeTests.heard(formation, music: "hard", frames: frames) {
                $0.steerKernel = { pipelines, u in pipelines.steerOrPlain(for: u) }
            }
            #expect(lean == 1 && step == frames, "\(lean) lean frames, \(step) steps")
            try Self.expectRounded(ours, whole)
        }
    }

    /// Expects two flocks a step from the same particles to be apart by rounding alone. Measured
    /// on an M1 Max: speeds 3e-7 at most, places 6e-8, and lights two half-float steps, by which
    /// the shorter kernel's sums of a scheme's colors round otherwise.
    static func expectRounded(_ ours: FlockRenderer, _ whole: FlockRenderer) throws {
        let positions = OrganicShapeTests.farthest(
            try ours.readPositions(), try whole.readPositions())
        let velocities = OrganicShapeTests.farthest(
            try ours.readVelocities(), try whole.readVelocities())
        let lights = OrganicShapeTests.lightPlaces(try ours.readLights(), try whole.readLights())
        let apart = "positions \(positions), velocities \(velocities), lights \(lights) units"
        let most = OrganicShapeTests.rounding
        #expect(positions <= most && velocities <= most && lights <= 2, "\(apart)")
    }

    /// A cannon (ADR 0511) eases the rings' own pull to 0, where its frames go to the lean kernel
    /// without the formations' code: a flock through that change steps as one on the whole
    /// kernels does, to the bit, the easing frames, which round otherwise, on the whole ones.
    @Test func aCannonsRingsStepLeanAsWhole() throws {
        var (eased, whole) = (0, 0)
        let ours = try CannonWiringTests.flock(lever: 1) { pipelines, u in
            guard u.form == .zero else {
                eased += 1
                return pipelines.steerOrPlain(for: u)
            }
            if Self.leanIsReady(pipelines, u) { whole += 1 }
            return nil
        }
        let held = try CannonWiringTests.flock(lever: 1) { pipelines, u in
            pipelines.steerOrPlain(for: u)
        }
        #expect(eased > 30 && whole > 30, "\(eased) frames easing, \(whole) lean at a whole cannon")
        #expect(ours.frame.amount == 1)
        #expect(try ours.renderer.readPositions() == held.renderer.readPositions())
        #expect(try ours.renderer.readVelocities() == held.renderer.readVelocities())
        #expect(try ours.renderer.readLights() == held.renderer.readLights())
    }

    /// Whether a frame with `u` steps with a lean kernel, once it is compiled, which this waits
    /// for; false for one whose features keep the whole kernel.
    static func leanIsReady(_ pipelines: FlockPipelines, _ u: FlockUniforms) -> Bool {
        guard !SteerIdle(u).isEmpty || u.swim.x > 0 else { return false }
        let deadline = Date() + 60
        while Date() < deadline {
            if pipelines.leanSteer(for: u).kernel !== pipelines.steerOrPlain(for: u) {
                return true
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
        Issue.record("no lean kernel for \(SteerIdle(u)) in 60 s")
        return false
    }

    /// With a share of the flock swimming, the body's kernel and the swimmers' run over the
    /// packed list alone (ADR 0508), and every particle steps as it does with the body's run
    /// over the whole flock, to the bit; at a share of 1 none is left for the body. Fails if the
    /// list drops a particle, or holds one twice or on the wrong side.
    @Test(arguments: [Float(0.05), 0.3, 1])
    func aPackedFlockStepsAsTheWholeOne(_ share: Float) throws {
        let made = try (0..<2).map { _ in try SwimmersWiringTests.renderer() }
        made[1].steerKernel = { pipelines, u in pipelines.steerOrPlain(for: u) }
        for renderer in made {
            // The list leaves out what is out in the larger world (ADR 0573).
            renderer.tuning[.largerWorld] = 0
            try SwimmersWiringTests.steps(renderer, 0..<SwimmersWiringTests.settled) { frame in
                if frame == 1 {
                    renderer.director.heardSnare.swimmers.pinned = Swimmers.Draw(share: share)
                }
            }
        }
        #expect(try #require(made[0].lastStep).swim.x == share)
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
        // Every streak starts where its particle was a step ago, a swimmer's too; the w holds
        // what a change of speed adds to one (`SpeedTrailShaders`).
        let before = SwimmersWiringTests.xyz(try made[0].readPositions())
        try SwimmersWiringTests.steps(
            made[0], SwimmersWiringTests.settled..<(SwimmersWiringTests.settled + 1)
        ) { _ in }
        #expect(SwimmersWiringTests.xyz(try made[0].readPreviousPositions()) == before)
        let count = made[0].particleCount
        let swimmers = (0..<UInt32(count)).filter { Swimmers.released($0, share: share) }.count
        #expect(try Self.packed(made[0]) == [UInt32(swimmers), UInt32(count - swimmers)])
        #expect(swimmers <= PackedFlock.threads(share: share, of: count))
        #expect(count - swimmers <= PackedFlock.threads(share: 1 - share, of: count))
    }

    /// Where some of the flock is out in the larger world, the list's third part holds them, which
    /// that world's kernel runs over: with the swimmers and the body each particle of the step's part
    /// is listed once, and all of the third are among those that may leave. Fails if one is dropped,
    /// so it never steps, or listed twice.
    @Test(arguments: [false, true]) func theListHoldsTheFarFlocksOnce(inParts: Bool) throws {
        let made = try SmallFlockWiringTests.run(lever: 1, inParts: inParts)
        let count = made.particleCount
        let words = try Self.words(made)
        let (swimmers, body, out) = (Int(words[0]), Int(words[1]), Int(words[2]))
        let part = swimmers + body + out
        #expect(inParts ? part < count && count % part == 0 : part == count)
        #expect(out > part / 200, "\(out) out")
        let list = words[PackedFlock.header...]
        let far = list[(list.startIndex + count)...].prefix(out)
        let all = list.prefix(swimmers) + list[..<(list.startIndex + count)].suffix(body) + far
        #expect(Set(all).count == part && all.allSatisfy { $0 < count })
        #expect(out <= PackedFlock.threads(share: PackedFlock.mostOut, of: part))
    }

    /// The list grows with the flock: after Particles is raised, every particle is stepped, a
    /// swimmer or not, and after a raise that fails the list still holds the flock there was.
    /// Fails if a rebuild keeps the list it had, which past its end left most of the flock still.
    @Test func aRaisedFlockIsPackedWhole() throws {
        let renderer = try SwimmersWiringTests.renderer()
        let small = renderer.packed.length
        let count = 32 * renderer.capacity
        try renderer.rebuild(capacity: count)
        let room = (PackedFlock.header + count) * MemoryLayout<UInt32>.stride
        #expect(renderer.packed.length >= room && small < room)
        #expect(throws: VisualizerError.self) { try renderer.rebuild(capacity: 1 << 40) }
        #expect(renderer.packed.length >= room)
        try SwimmersWiringTests.steps(renderer, 0..<SwimmersWiringTests.settled) { frame in
            if frame == 1 {
                renderer.director.heardSnare.swimmers.pinned = Swimmers.Draw(share: 0.9)
            }
        }
        #expect(try #require(renderer.lastStep).swim.x == 0.9)
        let before = try renderer.readPositions()
        let settled = SwimmersWiringTests.settled
        try SwimmersWiringTests.steps(renderer, settled..<(settled + 10)) { _ in }
        let still = zip(before, try renderer.readPositions()).filter { $0 == $1 }.count
        #expect(still < count / 1000, "\(still) of \(count) particles still")
    }

    /// How many swimmers and how many of the body the last step's list held.
    static func packed(_ renderer: FlockRenderer) throws -> [UInt32] {
        Array(try words(renderer).prefix(2))
    }

    /// The last step's list, its counts first.
    static func words(_ renderer: FlockRenderer) throws -> [UInt32] {
        let length = renderer.packed.length
        let shared = try #require(
            renderer.device.makeBuffer(length: length, options: .storageModeShared))
        let commands = try #require(renderer.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: renderer.packed, sourceOffset: 0, to: shared, destinationOffset: 0, size: length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let words = shared.contents().bindMemory(to: UInt32.self, capacity: length / 4)
        return Array(UnsafeBufferPointer(start: words, count: length / 4))
    }

    /// Any one feature on keeps its group's code in, and no other's.
    /// Fails with a feature missing from `SteerIdle.init`.
    @Test func aFeatureThatIsOnKeepsItsCode() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        renderer.tuning[.director] = 0
        try OrganicShapeTests.step(renderer, frames: 1)
        var still = try #require(renderer.lastStep)
        still.form = .zero
        #expect(SteerIdle(still) == SteerIdle(SteerIdle.groups))
        let on: [(SteerIdle, (inout FlockUniforms) -> Void)] = [
            (.notes, { $0.notes.2.w = 1 }), (.sides, { $0.voice.w = 1 }),
            (.notes, { $0.melodyPath.w = 1 }), (.sides, { $0.stereoSides.w = 1 }),
            (.sides, { $0.stereoSide.w = -1 }), (.sides, { $0.stereoLight.y = 1 }),
            (.sides, { $0.stereoLight.z = -1 }),
            (.drums, { $0.snare.x = -1 }), (.drums, { $0.snare.y = 1 }),
            (.drums, { $0.snare.z = 1 }), (.rare, { $0.kickTravel.x = 1 }),
            (.forms, { $0.form.w = 1 }), (.rare, { $0.fold.x = 1 }),
            (.rare, { $0.lightning.x = 1 }),
            (.rare, { $0.population.x = 1 }), (.rare, { $0.selfHold.x = 1 }),
        ]
        for (index, (group, turnOn)) in on.enumerated() {
            var u = still
            turnOn(&u)
            let left = SteerIdle(u)
            #expect(!left.contains(group), "feature \(index)")
            #expect(left == SteerIdle(still).subtracting(group), "feature \(index)")
        }
    }

    /// The kernels let a core of an Apple GPU step as many particles at a time as they ask for
    /// (ADR 0600), the lean ones too, which compile apart from the first.
    @Test func aCoreStepsAsManyParticlesAsAsked() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        guard renderer.device.supportsFamily(.apple7) else { return }
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        try OrganicShapeTests.step(renderer, frames: 1)
        let step = try #require(renderer.lastStep)
        #expect(Self.leanIsReady(renderer.pipelines, step))
        for kernel in [
            renderer.pipelines.steerPipeline, renderer.pipelines.leanSteer(for: step).kernel,
        ] {
            #expect(kernel.maxTotalThreadsPerThreadgroup == FlockPipelines.steerThreads)
        }
    }

    /// A lean kernel is nil, so its frames step with the whole one, while it compiles, which
    /// only the first ask starts, and for good once it fails, which is reported once.
    @Test func aLeanKernelIsCompiledOnceAndNeverWaitedFor() throws {
        let built = try FlockPipelines.forDevice(FlockRenderer.systemDevice()).steerPipeline
        let (asked, reports) = (Asked(), Asked())
        let lean = FlockLeanSteers(
            compile: { _, _, done in asked.add(done) }, report: { _ in reports.add { _ in } })
        for _ in 0..<3 {
            #expect(lean.pipeline(SteerKernel(.plain), .rare) == nil)
            #expect(lean.pipeline(SteerKernel(.plain), .notes) == nil)
        }
        #expect(asked.all.count == 2)
        asked.all[0](.success(built))
        asked.all[1](.failure(VisualizerError(description: "no")))
        for _ in 0..<3 {
            #expect(lean.pipeline(SteerKernel(.plain), .rare) === built)
            #expect(lean.pipeline(SteerKernel(.plain), .notes) == nil)
        }
        #expect(asked.all.count == 2)
        #expect(reports.all.count == 1)
    }

    /// The compiles asked for, held until the test ends them.
    private final class Asked: @unchecked Sendable {
        private let lock = NSLock()
        private var held: [FlockSteerPipelines.Done] = []
        var all: [FlockSteerPipelines.Done] { lock.withLock { held } }
        func add(_ done: @escaping FlockSteerPipelines.Done) { lock.withLock { held.append(done) } }
    }
}
