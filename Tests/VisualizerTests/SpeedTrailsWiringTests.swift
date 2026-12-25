import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The streaks a change of speed leaves (ADR 0589) on this Mac's GPU: a share of a caught flock
/// carries one as it stops and again as it is let go, none while its speed holds, whole and steered
/// by halves; and at Speed Trails 0 none has any, and the flock steps the same.
@Suite(.serialized, .largeStack) struct SpeedTrailsWiringTests {
    typealias Way = DetonationWiringTests.Way

    @Test(arguments: [Way.whole, .halves]) func aChangeOfSpeedLeavesAStreak(_ way: Way)
        async throws
    {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        /// The share of the particles with a streak and their mean seconds, as the flock brakes,
        /// has long been held, and is let go, and where it ends.
        func run(_ lever: Float) throws -> (seen: [(share: Float, seconds: Float)], [SIMD4<Float>])
        {
            let made = try DetonationWiringTests.flock(way)
            for held in [Tune.catchRelease, .quietRest] { made.tuning[held] = 0 }
            var caught = CatchRelease.Frame()
            (caught.edge, caught.least, caught.movers) = (-9, 0.05, 0.2)
            var trails = SpeedTrails.Frame()
            (trails.amount, trails.share, trails.brake) = (lever, 0.1, 0.25)
            (trails.release, trails.memory) = (0.3, 0.3)
            var seconds = 0.0
            made.directing = { [caught, trails] in
                $0.catching = caught
                $0.catching.amount = seconds >= 2.5 && seconds < 4.5 ? 1 : 0
                $0.speedTrails = seconds >= 2.5 ? trails : .init()
            }
            var seen: [(share: Float, seconds: Float)] = []
            var places: [SIMD4<Float>] = []
            for frame in 0..<Int(4.7 * fps) {
                seconds = Double(frame) / fps
                try DetonationWiringTests.step(made, frame, fps: fps)
                guard [2.6, 4.4, 4.6].contains(where: { Int($0 * fps) == frame }) else { continue }
                places = try made.readPositions()
                let long = try made.readPreviousPositions().map { max(-2 * $0.w, 0) }
                    .filter { $0 > 0.02 }
                seen.append(
                    (
                        Float(long.count) / Float(made.particleCount),
                        long.reduce(0, +) / Float(max(long.count, 1))
                    ))
            }
            return (seen, places)
        }
        let (seen, places) = try run(1)
        print("speed trails \(way): \(seen)")
        #expect(seen[0].share > 0.04 && seen[0].share < 0.12, "\(seen)")
        #expect(seen[1].share < 0.02, "\(seen)")
        #expect(seen[2].share > 0.03 && seen[2].share < 0.12, "\(seen)")
        #expect(seen[0].seconds > 0.05 && seen[2].seconds > 0.05, "\(seen)")
        let (none, same) = try run(0)
        #expect(none.allSatisfy { $0.share == 0 }, "\(none)")
        // Steered by halves, two runs of the same flock differ too.
        if way == .whole { #expect(same == places) }
    }
}
