import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The color the particles hand on, on the GPU (ADR 0588).
@Suite(.serialized, .largeStack) struct PigmentWiringTests {
    private static func played(
        _ lever: Double, seconds: Int, merges: Bool = true, sorts: Bool = true,
        fast: Bool = false
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning[.inheritedColor] = lever
        if !sorts { made.sortSteps = 0 }
        if fast { made.halfSteer.least = 1 }
        made.follow(
            track: VisualizedTrack(title: "Pigments", artist: "Test", genre: "Techno"), seed: 7)
        // One by one, a pass's last bit doesn't hang on which others run (ADR 0569).
        made.afterSteer.isOff = !merges
        // Three hues spread over the wheel.
        made.tuning[.schemeDraw] = 0.64
        made.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .heading)!)
        if lever > 0 { made.directing = { $0.pigments.amount = 1 } }
        try play(made, 0..<seconds, fast: fast)
        return made
    }

    private static func play(
        _ made: FlockRenderer, _ seconds: Range<Int>, fast: Bool = false
    ) throws {
        let fps = fast ? 120 : 60
        for second in seconds {
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<fps {
                made.encodeStep(
                    features: DirectorTests.hard(Double(second) + Double(frame) / Double(fps)),
                    dt: 1 / Float(fps), on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
    }

    /// Each particle's pigment by identity, -1 for none; the flock is put back in that order.
    private static func pigments(_ made: FlockRenderer) throws -> [Int] {
        try made.restoreOrder()
        let held = try #require(made.sorter.marks[.pigment])
        let read = try #require(
            made.device.makeBuffer(length: held.length, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: held, sourceOffset: 0, to: read, destinationOffset: 0, size: held.length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let words = read.contents().bindMemory(to: UInt32.self, capacity: made.particleCount)
        return (0..<made.particleCount).map { words[$0] >> 16 & 1 == 0 ? -1 : Int(words[$0] & 3) }
    }

    /// Over twenty seconds of kicks every particle has a pigment, none dies out for good, though
    /// one may be scarce until the next is given, or takes the flock, and particles near each other
    /// share theirs well past chance. On a fast display in parts too, where the pigments and the
    /// tempers take turns.
    @Test(arguments: [false, true])
    func neighborsShareAPigmentAndNoneTakesTheFlock(fast: Bool) throws {
        let made = try Self.played(1, seconds: 12, fast: fast)
        var (pigments, shares): ([Int], [Double]) = ([], [])
        var most = [0.0, 0, 0, 0]
        for second in stride(from: 12, through: 20, by: 2) {
            if second > 12 { try Self.play(made, second - 2..<second, fast: fast) }
            pigments = try Self.pigments(made)
            shares = (0..<4).map { color in
                Double(pigments.filter { $0 == color }.count) / Double(pigments.count)
            }
            most = zip(most, shares).map { max($0, $1) }
            #expect(!pigments.contains(-1))
            #expect(shares.allSatisfy { $0 < 0.8 }, "\(shares)")
        }
        #expect(most.allSatisfy { $0 > 0.02 }, "\(most)")
        let places = try made.readPositions()
        var cells: [SIMD3<Int>: [Int]] = [:]
        for (index, place) in places.enumerated() {
            let cell = SIMD3<Int>((SIMD3(place.x, place.y, place.z) / 0.1).rounded(.down))
            cells[cell, default: []].append(pigments[index])
        }
        var (same, pairs) = (0.0, 0.0)
        for near in cells.values where near.count >= 8 {
            for color in 0..<4 {
                let count = Double(near.filter { $0 == color }.count)
                same += count * (count - 1)
            }
            pairs += Double(near.count * (near.count - 1))
        }
        let chance = shares.reduce(0) { $0 + $1 * $1 }
        #expect(
            pairs > 0 && same / pairs > chance + 0.3 * (1 - chance), "\(same / pairs) \(chance)")
    }

    /// On a fast display a flock in parts hands the pigments on in a step and the other kinds in the
    /// next, and each for every second there was; on a slower one, or whole, all in every step.
    @Test func theKindsTakeTurnsAndLoseNoTime() {
        for (dt, inParts, together) in [
            (Float(1.0 / 120), true, false), (1.0 / 120, false, true), (1.0 / 60, true, true),
        ] {
            var turns = HandingTurns()
            var handed = SIMD3<Float>.zero
            for _ in 0..<12 {
                turns.next()
                let all = [HandingTurns.Kind.pigments, .tempers, .hearing].map {
                    turns.seconds($0, dt, inParts: inParts)
                }
                #expect(((all[0] == nil) != (all[1] == nil)) == !together)
                #expect((all[1] == nil) == (all[2] == nil))
                handed += SIMD3(all[0] ?? 0, all[1] ?? 0, all[2] ?? 0)
            }
            #expect(abs(handed - 12 * dt).max() < 1.5 * dt)
        }
    }

    /// Two runs of a seed give every particle the same pigment, though the sort lays a cell's
    /// particles out another way each time, and so does one that never sorts: each keeps its own
    /// as the sort moves it (ADR 0622).
    @Test func aSeedGivesTheSamePigments() throws {
        let runs = try [true, true, false].map {
            try Self.pigments(Self.played(1, seconds: 6, merges: false, sorts: $0))
        }
        #expect(runs[0] == runs[1] && runs[0] == runs[2])
    }

    /// At 0 no pass runs and no buffer is made; at 1 the same flock moves the same, in other light.
    @Test func atZeroNothingRunsAndTheMotionIsTheSame() throws {
        let off = try Self.played(0, seconds: 3, merges: false)
        let on = try Self.played(1, seconds: 3, merges: false)
        #expect(off.sorter.marks[.pigment] == nil && !PigmentField.runs(off.direction))
        #expect(!off.passesAfterSteer(try #require(off.lastStep)).contains(.pigment))
        #expect(on.passesAfterSteer(try #require(on.lastStep)).contains(.pigment))
        #expect(try off.readPositions() == on.readPositions())
        #expect(try off.readVelocities() == on.readVelocities())
        #expect(try off.readLights() != on.readLights())
        #expect(off.direction?.scheme == on.direction?.scheme)
    }
}
