import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flock's own time (ADR 0547) on this Mac's GPU: a caught region's particles all but stop
/// while the rest and its movers go on, whole, steered by halves or over the wide canvas (ADR
/// 0538), each keeps its velocity, so it goes on at its speed when it is let go, and with nothing
/// held no pass runs and nothing is made.
@Suite(.serialized, .largeStack) struct LocalTimeWiringTests {
    typealias Way = DetonationWiringTests.Way

    /// Each particle's place in the last step, how far it went in it, a second, and the speed its
    /// velocity says.
    static func moves(_ made: FlockRenderer) throws -> (moved: [Float], stored: [Float]) {
        let dt = try #require(made.lastStep).motion.x
        let (now, before) = (try made.readPositions(), try made.readPreviousPositions())
        let velocities = try made.readVelocities()
        return (
            zip(now, before).map {
                simd_distance(SIMD3($0.x, $0.y, $0.z), SIMD3($1.x, $1.y, $1.z)) / dt
            },
            velocities.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
        )
    }

    static func middle(_ all: [Float]) -> Float { all.sorted()[all.count / 2] }

    @Test(arguments: Way.allCases) func aHeldFlockStopsAndGoesOn(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try DetonationWiringTests.flock(way)
        for lever in [Tune.catchRelease, .quietRest] { made.tuning[lever] = 0 }
        let fps = way == .halves ? 120.0 : 60
        let begins = Int((way == .wide ? 8 : 3) * fps)
        for frame in 0..<begins { try DetonationWiringTests.step(made, frame, fps: fps) }
        #expect(made.canvas.isOn == (way == .wide))
        #expect(made.localTime.kept == nil && made.lastStep?.densityDrag.w == 0)
        let free = Self.middle(try Self.moves(made).moved)

        // The region covers everything, but for the movers.
        var caught = CatchRelease.Frame()
        (caught.amount, caught.edge, caught.least, caught.movers) = (1, -9, 0.05, 0.2)
        made.directing = { [caught] in $0.catching = caught }
        for frame in begins..<(begins + 12) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        #expect(made.passesAfterSteer(try #require(made.lastStep)).contains(.localTime))
        let held = try Self.moves(made)
        let told = "free \(free), held \(Self.middle(held.moved)), kept \(Self.middle(held.stored))"
        print("local time \(way): \(told)")
        // The music's own kicks light some of it, which go on.
        #expect(Self.middle(held.moved) < 0.35 * free, "\(told)")
        #expect(Self.middle(held.stored) > 0.5 * free, "\(told)")
        let going = held.moved.filter { $0 > 0.5 * free }.count
        #expect(going > held.moved.count / 10, "\(going) go on")

        made.directing = nil
        try DetonationWiringTests.step(made, begins + 12, fps: fps)
        #expect(!made.passesAfterSteer(try #require(made.lastStep)).contains(.localTime))
        #expect(Self.middle(try Self.moves(made).moved) > 0.5 * free)
    }

    /// Fails if a strike (`HitStrike`) throws a held flock with the whole of a pass after the steer,
    /// not the share a turn gives it.
    @Test func aStrikeTakesAHeldShareOfASlam() async throws {
        try await FlockPipelines.accentsBuilt()
        func thrown(held: Bool) throws -> Float {
            let made = try DetonationWiringTests.flock(.halves)
            for lever in [Tune.catchRelease, .quietRest] { made.tuning[lever] = 0 }
            for frame in 0..<360 { try DetonationWiringTests.step(made, frame, fps: 120) }
            var caught = CatchRelease.Frame()
            (caught.amount, caught.edge, caught.least, caught.movers) = (1, -9, 0.05, 0)
            func directs(kick: Bool) {
                made.directing = { [caught] in
                    if held { $0.catching = caught }
                    if kick { $0.kickWave = 0.6 }
                }
            }
            directs(kick: false)
            for frame in 360..<366 { try DetonationWiringTests.step(made, frame, fps: 120) }
            let before = try made.readVelocities()
            made.fire(.slam)
            var struck = 0
            for frame in 366..<374 {
                directs(kick: frame == 366)
                try DetonationWiringTests.step(made, frame, fps: 120)
                if !made.halfSteer.struck.isEmpty { struck += 1 }
            }
            #expect(struck > 0)
            return Self.middle(
                zip(try made.readVelocities(), before).map {
                    simd_distance($0.lowHalf, $1.lowHalf)
                })
        }
        let (held, free) = (try thrown(held: true), try thrown(held: false))
        print("a slam throws a held flock \(held), a free one \(free)")
        #expect(held < 0.35 * free)
    }
}
