import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The collision and the snap (ADR 0566) on this Mac's GPU, fired by hand: each moves the flock while
/// it runs, whole, steered by halves or over the wide canvas (ADR 0538), and at its lever's 0 the
/// flock is the same to the bit as with none asked for.
@Suite(.serialized, .largeStack) struct StagedWiringTests {
    typealias Way = DetonationWiringTests.Way

    static func flock(_ way: Way = .whole, lever: Double = 1) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(way)
        for held in [Tune.chainDetonation, .slam] { made.tuning[held] = 0 }
        for tune in [Tune.collision, .snap] { made.tuning[tune] = lever }
        return made
    }

    /// The share of the particles two flocks hold more than a tenth of a radius apart.
    static func moved(_ one: FlockRenderer, _ other: FlockRenderer) throws -> Double {
        let (a, b) = (
            try BassNoteWiringTests.places(one), try BassNoteWiringTests.places(other)
        )
        return Double(zip(a, b).count { simd_distance($0, $1) > 0.1 }) / Double(a.count)
    }

    @Test(arguments: Way.allCases, [StagedImpact.Kind.collision, .snap])
    func itMovesTheBody(_ way: Way, _ kind: StagedImpact.Kind) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let begins = Int((way == .wide ? 8 : 4) * fps)
        let made = [try Self.flock(way), try Self.flock(way)]
        for frame in 0..<(begins + Int((Double(StagedImpact.handLead) + 0.25) * fps)) {
            if frame == begins { made[1].fire(kind == .collision ? .collision : .snap) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: fps) }
        }
        let passes = made[1].passesAfterSteer(try #require(made[1].lastStep))
        #expect(passes.contains(kind == .collision ? .collision : .snap))
        #expect(!passes.contains(kind == .collision ? .snap : .collision))
        let moved = try Self.moved(made[0], made[1])
        print("\(kind) \(way): \(moved) of the flock moved")
        #expect(moved > 0.3)
        #expect(try made[1].readPositions().allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<150 {
            if frame == 20 { made[1].fire(.collision) }
            if frame == 80 { made[1].fire(.snap) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: 60) }
            let passes = made[1].passesAfterSteer(try #require(made[1].lastStep))
            #expect(passes.isDisjoint(with: [.collision, .snap]))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
    }
}
