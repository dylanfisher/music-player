import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The collision, the snap (ADR 0566) and the flyby (ADR 0577) on this Mac's GPU, fired by hand: each moves the flock while
/// it runs, whole, steered by halves or over the wide canvas (ADR 0538), and at its lever's 0 the
/// flock is the same to the bit as with none asked for.
@Suite(.serialized, .largeStack) struct StagedWiringTests {
    typealias Way = DetonationWiringTests.Way

    static func flock(_ way: Way = .whole, lever: Double = 1) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(way)
        // Flocks past the edge (ADR 0603) would send out particles of their own.
        for held in [Tune.chainDetonation, .slam, .smallFlocks] { made.tuning[held] = 0 }
        for tune in [Tune.collision, .snap, .flyby] { made.tuning[tune] = lever }
        return made
    }

    /// The share of the particles two flocks hold more than a tenth of a radius apart.
    static func moved(_ one: FlockRenderer, _ other: FlockRenderer) throws -> Double {
        let (a, b) = (
            try BassNoteWiringTests.places(one), try BassNoteWiringTests.places(other)
        )
        return Double(zip(a, b).count { simd_distance($0, $1) > 0.1 }) / Double(a.count)
    }

    static let kinds: [StagedImpact.Kind: (fires: FlockRenderer.HandEvent, pass: AfterSteer)] = [
        .collision: (.collision, .collision), .snap: (.snap, .snap), .flyby: (.flyby, .flyby),
    ]

    @Test(arguments: Way.allCases, StagedImpact.Kind.allCases)
    func itMovesTheBody(_ way: Way, _ kind: StagedImpact.Kind) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let begins = Int((way == .wide ? 8 : 4) * fps)
        let made = [try Self.flock(way), try Self.flock(way)]
        let (fires, pass) = try #require(Self.kinds[kind])
        let lead = Double(kind == .flyby ? FlybyMoments.handLead : StagedImpact.handLead)
        for frame in 0..<(begins + Int((lead + 0.25) * fps)) {
            if frame == begins { made[1].fire(fires) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: fps) }
        }
        let passes = made[1].passesAfterSteer(try #require(made[1].lastStep))
        #expect(passes.intersection([.collision, .snap, .flyby]) == pass)
        let moved = try Self.moved(made[0], made[1])
        print("\(kind) \(way): \(moved) of the flock moved")
        #expect(moved > 0.3)
        #expect(try made[1].readPositions().allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<150 {
            if frame == 20 { made[1].fire(.collision) }
            if frame == 60 { made[1].fire(.snap) }
            if frame == 100 { made[1].fire(.flyby) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: 60) }
            let passes = made[1].passesAfterSteer(try #require(made[1].lastStep))
            #expect(passes.isDisjoint(with: [.collision, .snap, .flyby]))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
    }

    /// The flyby's tail reaches past the old edge (ADR 0573) on the side the mass is on, whole and
    /// steered by halves, where the music alone sends out few.
    @Test(arguments: [Way.whole, .halves]) func aFlybysTailLeavesTheBody(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let fires = Int(4 * fps)
        var near = SIMD3<Float>.zero
        let past = try [true, false].map { flies in
            let made = try Self.flock(way)
            for frame in 0..<Int(8.2 * fps) {
                if flies, frame == fires { made.fire(.flyby) }
                try DetonationWiringTests.step(made, frame, fps: fps)
                // The way is taken from the view as it starts.
                if flies, frame == fires + 1 {
                    near = try #require(made.pose).camera.facing * made.stagedFrame.path.near
                }
            }
            return try BassNoteWiringTests.places(made).count {
                simd_length($0) > LargerWorldGrid.border * FlockSpace.gridHalfWidth
                    && simd_dot(simd_normalize($0), near) > 0.7
            }
        }
        print("flyby \(way): \(past[0]) past the old edge, \(past[1]) with none")
        #expect(past[0] > 200 && past[0] > 3 * past[1])
    }
}
