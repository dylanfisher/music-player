import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The swimmers' step and the flocks' without the code idle in them (ADR 0505).
@Suite(.serialized, .largeStack) struct LeanStepsTests {
    /// Each group in the steer's helpers has the constant its code goes by there. Fails if a group
    /// is added or moved without `SteerIdle.shared`'s indices following.
    @Test func eachGroupsConstantIsItsOwn() {
        #expect(
            SteerIdle([]).helpersCode == [8: 1, 11: 1, 12: 1, 14: 1, 16: 1, 18: 1, 19: 1, 20: 1])
        #expect(
            SteerIdle.rare.helpersCode == [8: 0, 11: 1, 12: 1, 14: 1, 16: 1, 18: 1, 19: 1, 20: 1])
        #expect(
            SteerIdle.builds.helpersCode == [8: 1, 11: 0, 12: 1, 14: 1, 16: 1, 18: 1, 19: 1, 20: 1])
        #expect(
            SteerIdle.seldom.helpersCode == [8: 1, 11: 1, 12: 0, 14: 1, 16: 1, 18: 1, 19: 1, 20: 1])
        #expect(
            SteerIdle.ownColors.helpersCode == [
                8: 1, 11: 1, 12: 1, 14: 0, 16: 1, 18: 1, 19: 1, 20: 1,
            ])
        #expect(
            SteerIdle.voice.helpersCode == [8: 1, 11: 1, 12: 1, 14: 1, 16: 0, 18: 1, 19: 1, 20: 1])
        #expect(
            SteerIdle.release.helpersCode == [
                8: 1, 11: 1, 12: 1, 14: 1, 16: 1, 18: 0, 19: 1, 20: 1,
            ])
        #expect(
            SteerIdle.lumps.helpersCode == [8: 1, 11: 1, 12: 1, 14: 1, 16: 1, 18: 1, 19: 0, 20: 1])
        #expect(
            SteerIdle.hues.helpersCode == [8: 1, 11: 1, 12: 1, 14: 1, 16: 1, 18: 1, 19: 1, 20: 0])
    }

    /// Two flocks of one song, a share of each swimming and a share in flocks of their own, step alike
    /// from the same particles and grids with the one's kernels whole and the other's lean, as with
    /// both whole.
    /// With the scheme giving all of the color, half of it and none, and with a build's and a rare
    /// look's lanes on. Fails if a lean kernel leaves out code the step runs.
    @Test(arguments: [(Float(1), false), (1, true), (0.5, true), (0, false)])
    func aLeanStepGivesTheSame(scheme: Float, busy: Bool) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try (0..<2).map { _ in try Self.flock(scheme: scheme, busy: busy) }
        for flock in made { try Self.step(flock, 0..<600) }
        // No temper handed on from here, which is by lot, and one's uniforms for both, whose
        // directors read their own flocks.
        for flock in made {
            flock.directing = {
                ($0.tempers.most, $0.swimmers.share) = (0.5, 0.4)
                ($0.tempers.rate, $0.tempers.gift) = (0, nil)
            }
        }
        nonisolated(unsafe) var given: FlockUniforms?
        let own = made[0].steerUniforms
        made[0].steerUniforms = {
            own?(&$0)
            given = $0
        }
        made[1].steerUniforms = { $0 = given! }
        // Until each one's density and its sort are of the same particles.
        for frame in 600..<605 { _ = try Self.gaps(made, frame) }
        for (index, lean) in [false, true, false, true].enumerated() {
            made[1].stepsWhole = !lean
            let gaps = try Self.gaps(made, 605 + index)
            for gap in [gaps.swimmers, gaps.flocks] {
                #expect(gap.speed <= OrganicShapeTests.rounding, "lean \(lean) \(gaps)")
                #expect(gap.place <= OrganicShapeTests.rounding, "lean \(lean) \(gaps)")
                #expect(gap.light <= OrganicShapeTests.lightRounding, "lean \(lean) \(gaps)")
            }
        }
        let u = try #require(given)
        #expect(u.swim.x > 0 && made[0].lastStep?.waveGrid.w == 1)
        #expect(SteerIdle(u).isDisjoint(with: [.lumps, .builds, .release]) == busy)
        #expect(SteerIdle(u).contains(.ownColors) == (scheme == 1))
    }

    /// How far apart nine tenths of the swimmers and of the flocks are at most; the rest are by what
    /// the two's own flashes and waves hold.
    private struct Gaps {
        typealias Gap = (speed: Float, place: Float, light: Float)
        var swimmers: Gap
        var flocks: Gap
    }

    /// Those after a step from the same particles and grids.
    private static func gaps(_ made: [FlockRenderer], _ frame: Int) throws -> Gaps {
        try copy(made[0], to: made[1])
        let before = Dictionary(
            uniqueKeysWithValues: zip(try identities(made[0]), try made[0].readPositions()))
        let marks = Dictionary(
            uniqueKeysWithValues: zip(try identities(made[0]), try tempers(made[0])))
        for flock in made { try step(flock, frame..<(frame + 1)) }
        // By identity, since a sort may lay each one's out another way.
        for flock in made { try flock.restoreOrder() }
        let share = try #require(made[0].lastStep).swim.x
        let positions = try made.map { try $0.readPositions() }
        let velocities = try made.map { try $0.readVelocities() }
        let lights = try made.map { try $0.readLights().map { SIMD4<Float>($0) } }
        func apart(_ group: [Int]) throws -> Gaps.Gap {
            let moved = group.filter { positions[0][$0] != before[UInt32($0)] }.count
            try #require(moved > 1000 && moved > group.count / 2, "\(moved) of \(group.count)")
            func gap(_ values: [[SIMD4<Float>]]) -> Float {
                group.map { simd_length(values[0][$0] - values[1][$0]) }.sorted()[
                    group.count * 9 / 10]
            }
            return (gap(velocities), gap(positions), gap(lights))
        }
        let all = positions[0].indices
        return Gaps(
            swimmers: try apart(
                all.filter {
                    marks[UInt32($0)] == 0 && Swimmers.released(UInt32($0), share: share)
                }),
            flocks: try apart(all.filter { marks[UInt32($0)] != 0 }))
    }

    private static func flock(scheme: Float, busy: Bool) throws -> FlockRenderer {
        let made = try HalfSteerTests.flock()
        made.stepsWhole = true
        made.tuning[.manyFlocks] = 1
        made.tuning[.swimmers] = 1
        // Colors and what is heard handed on by lot, and what each one's own grids hold: a fright, a
        // turning, a flash and the dark after a kick.
        for lever in [
            Tune.inheritedColor, .shoaling, .shakenFlocks, .listeningAreas, .circlingFlocks,
            .flashTravel, .lightDrain, .carriedLight, .turnGlint,
        ] {
            made.tuning[lever] = 0
        }
        made.follow(track: VisualizedTrack(title: "Lean", artist: "Test", genre: "Techno"), seed: 7)
        made.directing = { ($0.tempers.most, $0.swimmers.share) = (0.5, 0.4) }
        made.steerUniforms = { u in
            u.scheme.0.w = scheme
            guard busy else { return }
            (u.release.x, u.densityDrag.y, u.breath.w) = (0.3, 0.2, 0.2)
        }
        return made
    }

    private static func step(_ made: FlockRenderer, _ frames: Range<Int>) throws {
        let commands = try #require(made.makeCommandBuffer())
        for frame in frames {
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
    }

    private static func copy(_ from: FlockRenderer, to: FlockRenderer) throws {
        let commands = try #require(from.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        for buffer in [\FlockRenderer.positions, \.velocities, \.previous, \.lights, \.identities] {
            let (one, other) = (from[keyPath: buffer], to[keyPath: buffer])
            blit.copy(
                from: one, sourceOffset: 0, to: other, destinationOffset: 0, size: one.length)
        }
        if let one = from.sorter.marks[.temper], let other = to.sorter.marks[.temper] {
            blit.copy(
                from: one, sourceOffset: 0, to: other, destinationOffset: 0, size: one.length)
        }
        let (one, other) = (from.swarmGrid.tempers, to.swarmGrid.tempers)
        if let votes = one.votes, let otherVotes = other.votes, let like = one.like,
            let otherLike = other.like, let going = one.going, let otherGoing = other.going
        {
            blit.copy(
                from: votes, sourceOffset: 0, to: otherVotes, destinationOffset: 0,
                size: votes.length)
            blit.copy(from: like, to: otherLike)
            blit.copy(from: going, to: otherGoing)
        }
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
    }

    /// The particle at each place.
    private static func identities(_ made: FlockRenderer) throws -> [UInt32] {
        try words(made, made.identities)
    }

    /// The temper of the particle at each place, 0 the body's.
    private static func tempers(_ made: FlockRenderer) throws -> [UInt32] {
        try words(made, try #require(made.sorter.marks[.temper]))
    }

    private static func words(_ made: FlockRenderer, _ held: MTLBuffer) throws -> [UInt32] {
        let read = try #require(
            made.device.makeBuffer(length: held.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(from: held, sourceOffset: 0, to: read, destinationOffset: 0, size: held.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let words = read.contents().bindMemory(to: UInt32.self, capacity: made.particleCount)
        return (0..<made.particleCount).map { words[$0] }
    }
}
