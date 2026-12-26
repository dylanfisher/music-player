import Metal
import Testing

@testable import Analysis
@testable import Visualizer

/// Half of the flock's lines drawn anew a frame, the other half held (ADR 0606).
@Suite(.serialized, .largeStack) struct LineTurnsTests {
    /// Fails if a frame leaves lines out or adds any twice: where the last frame drew the other
    /// half, where it drew the whole flock, as a late one does, and where it was another size.
    @Test func aFrameHoldsEveryLine() throws {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        for flock in made {
            flock.halfSteer.tick = 1.0 / 120
            // Which particles share a part follows the sort, whose order in a cell isn't fixed.
            flock.sortSteps = 0
            try HalfSteerTests.step(flock, 0..<60)
        }
        made[0].lineTurns.isOff = true
        let sizes = [(640, 360), (480, 270)]
        let targets = try made.map { flock in
            try sizes.map { try flock.makeTarget(width: $0.0, height: $0.1) }
        }
        let frames: [(size: Int, dt: Float, isHalf: Bool)] = [
            (0, 1.0 / 120, true), (0, 1.0 / 120, true), (0, 1.0 / 30, false), (0, 1.0 / 120, true),
            (1, 1.0 / 120, true), (0, 1.0 / 120, true), (0, 1.0 / 120, true),
        ]
        for (at, frame) in frames.enumerated() {
            let light = try (0..<2).map { index in
                let commands = try #require(made[index].makeCommandBuffer())
                made[index].encodeFrame(
                    into: targets[index][frame.size], features: DirectorTests.hard(0.5),
                    dt: frame.dt, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
                return try made[index].pixels(of: targets[index][frame.size]).reduce(0, +)
            }
            #expect(made[1].lineTiles?.isHalf == frame.isHalf, "frame \(at)")
            #expect(abs(light[1] / light[0] - 1) < 0.01, "frame \(at): \(light)")
        }
    }

    /// Fails if a sort, which moves particles from one half to the other, leaves some out of the
    /// frame after it and adds others twice, or if one in slices (ADR 0611) moves any there. The flock
    /// stands still, so each pixel is the whole drawing's.
    @Test(arguments: [4, 16]) func aSortLosesNoLine(every steps: Int) throws {
        let made = try (0..<2).map { _ in try HalfSteerTests.flock() }
        for flock in made {
            flock.halfSteer.tick = 1.0 / 120
            flock.sortSteps = 0
            try HalfSteerTests.step(flock, 0..<60)
            flock.sortSteps = steps
        }
        made[0].lineTurns.isOff = true
        let targets = try made.map { try $0.makeTarget(width: 640, height: 360) }
        for at in 0..<(steps == 4 ? 12 : 40) {
            let drawn = try (0..<2).map { index in
                let commands = try #require(made[index].makeCommandBuffer())
                made[index].encodeFrame(
                    into: targets[index], features: DirectorTests.hard(0.5), dt: 1e-6,
                    headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                #expect(commands.error == nil)
                return try made[index].pixels(of: targets[index])
            }
            let apart = zip(drawn[0], drawn[1]).reduce(0) { $0 + abs($1.0 - $1.1) }
            // Some 0.0012 is the packed tiles' rounding; a sort's frame without them was 0.0056.
            #expect(apart < 0.0025 * drawn[0].reduce(0, +), "frame \(at): \(apart)")
        }
    }
}
