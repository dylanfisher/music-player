import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The stillness that spreads (ADR 0589) on this Mac's GPU: it passes outward through a part of the
/// flock, never all of it, and once broken the flock goes on, whole and steered by halves, a second
/// time as the first.
@Suite(.serialized, .largeStack) struct SpreadingFreezeWiringTests {
    typealias Way = DetonationWiringTests.Way

    /// The grid's textures take none of the steer's or the swimmers', which stay bound over it: at
    /// theirs a hit's place read the stillness, and the swimmers' shapes were written over it.
    @Test func theGridLeavesTheSteersTexturesBound() {
        let steers = Set(0..<CellForces.index + 4).union(
            SwimmerShape.textureIndex...SwimmerShape.textureIndex + 1)
        #expect(
            steers.isDisjoint(with: [
                SpreadingFreezeShaders.beforeIndex, SpreadingFreezeShaders.afterIndex,
            ]))
    }

    @Test(arguments: [Way.whole, .halves]) func stillnessPassesOutwardAndBreaks(_ way: Way)
        async throws
    {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try DetonationWiringTests.flock(way)
        for held in [Tune.catchRelease, .quietRest] { made.tuning[held] = 0 }
        var freeze = SpreadingFreeze.Frame()
        (freeze.amount, freeze.place) = (1, SIMD3(0.4, 0.1, 0))
        (freeze.reach, freeze.speed, freeze.least, freeze.movers) = (0.9, 1.1, 0.05, 0.2)
        freeze.dims = 0.6
        var seconds = 0.0
        made.directing = { [freeze] in
            // One before it, so the grid must clear between them.
            let since = seconds < 2.5 ? seconds - 0.5 : seconds - 3
            guard since >= 0, since < (seconds < 2.5 ? 1.5 : 2.3) else { return }
            $0.freeze = freeze
            if since >= (seconds < 2.5 ? 0.7 : 1.5) { $0.freeze.breaking = 4 }
        }
        /// The share of the particles that all but stopped, and how far from the start they lie in
        /// the middle, in body radii.
        var seen: [(still: Float, far: Float)] = []
        for frame in 0..<Int(5.5 * fps) {
            seconds = Double(frame) / fps
            try DetonationWiringTests.step(made, frame, fps: fps)
            guard [2.9, 3.35, 4.4, 5.2].contains(where: { Int($0 * fps) == frame }) else {
                continue
            }
            let step = try #require(made.lastStep)
            let (moves, places) = (
                try LocalTimeWiringTests.moves(made), try made.readPreviousPositions()
            )
            let from =
                SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
                + step.reach.x * freeze.place
            let far = zip(zip(moves.moved, moves.stored), places).filter {
                $0.0.0 < 0.3 * $0.0.1
            }.map { simd_distance(SIMD3($0.1.x, $0.1.y, $0.1.z), from) / step.reach.x }
            seen.append(
                (
                    Float(far.count) / Float(places.count),
                    far.isEmpty ? 0 : LocalTimeWiringTests.middle(far)
                ))
        }
        print("spreading freeze \(way): \(seen)")
        #expect(seen[0].still < 0.02, "\(seen)")
        #expect(seen[1].still > 0.01 && seen[2].still > 1.5 * seen[1].still, "\(seen)")
        #expect(seen[2].still < 0.7 && seen[2].far > 1.2 * seen[1].far, "\(seen)")
        #expect(seen[3].still < 0.05, "\(seen)")
        #expect(made.lastStep?.densityDrag.w == 0)
    }
}
