import Foundation
import TestSupport
import Testing

@testable import Choreography

/// The beat's light pump (quality round 1): a beat raises the light by at most a third, which
/// moves a quarter of the frame's light, in a main part, and less as the music calms, by the
/// director's `pumpMost`, not a clamp on the frame.
@Suite(.largeStack) struct BeatPumpTests {
    /// The pump's depth at the top of a beat with `base`, as the renderer and the flash
    /// accounting read it: unbounded, and held to the director's most.
    static func depths(_ frames: [DirectorTests.Frame], base: TuningValues) -> [(
        raw: Float, held: Float, most: Float
    )] {
        frames.map { frame in
            let direction = frame.direction
            let t = DirectedTuning(base: base, direction: direction)
            let raw =
                t.float(.beatPulse) * t.float(.kickHardness) * direction.kick
                * direction.look.strobe
            return (raw, Direction.pump(raw, most: direction.pumpMost), direction.pumpMost)
        }
    }

    @Test func aHardTracksBeatMovesAtMostAQuarterOfTheLight() {
        let base = TuningValues()
        let hard = Self.depths(
            DirectorTests.run(seconds: 90, base: base, source: DirectorTests.hard), base: base)
        // Unbounded, the hard beat with its strobe raises the light by more than a third.
        #expect((hard.map(\.raw).max() ?? 0) > Direction.mainPump * 1.5)
        for depth in hard {
            #expect(depth.held <= Direction.mainPump + 1e-6)
            // The light at the top of the beat less the light under it, over the top.
            #expect(depth.held / (1 + depth.held) <= 0.25 + 1e-6)
        }
    }

    @Test func aCalmTracksPumpIsShallowerThanAHardOnes() {
        let base = TuningValues()
        let hard = Self.depths(
            DirectorTests.run(seconds: 90, base: base, source: DirectorTests.hard), base: base)
        let calm = Self.depths(
            DirectorTests.run(seconds: 90, base: base, source: DirectorTests.ambient), base: base)
        func mean(_ values: [Float]) -> Float { values.reduce(0, +) / Float(values.count) }
        let late = calm.suffix(60 * 30).map(\.most)
        #expect(mean(late) < mean(hard.suffix(60 * 30).map(\.most)) - 0.1, "\(mean(late))")
        #expect(late.allSatisfy { $0 >= Direction.calmPump - 1e-6 })
        #expect(abs(Direction.pumpMost(calm: 1) - Direction.calmPump) < 1e-6)
        #expect(Direction.pumpMost(calm: 0) == Direction.mainPump)
    }

    /// The most eases with the shown calm, so the pump never steps in a frame.
    @Test func theMostNeverJumps() {
        let base = TuningValues()
        let frames = DirectorTests.run(seconds: 60, base: base) { seconds in
            seconds < 30 ? DirectorTests.ambient(seconds) : DirectorTests.hard(seconds)
        }
        for (a, b) in zip(frames, frames.dropFirst()) {
            #expect(abs(a.direction.pumpMost - b.direction.pumpMost) < 0.01)
        }
    }
}
