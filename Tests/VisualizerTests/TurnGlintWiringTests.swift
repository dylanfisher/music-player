import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The light the flocks out of the body catch as they turn, on the GPU (ADR 0661).
@Suite(.serialized, .largeStack) struct TurnGlintWiringTests {
    /// Against the same flock at 0, its near side brightens as it turns from the predator, the far side a
    /// moment later and not with it, and both are as they were when the turn is over; the body never changes,
    /// nor what goes straight. Fails if the front lights the flock at once, or the glint stays.
    @Test func theFlashCrossesAFlockWithItsTurn() throws {
        let (on, off) = (try ShoalWiringTests.lit(glint: 1), try ShoalWiringTests.lit(glint: 0))
        let near = zip(on, off).map { $0.near / $1.near }
        let far = zip(on, off).map { $0.far / $1.far }
        print("turn glint near \(near)\nturn glint far \(far)")
        let peaks = try (near: #require(near.max()), far: #require(far.max()))
        // What doesn't turn gives up a little for it.
        let (straight, over) = (near[0], near.last!)
        #expect(straight > 0.9 && straight < 1.01 && abs(over - straight) < 0.02, "\(near)")
        #expect(peaks.near > straight + 0.12 && peaks.far > straight + 0.08, "\(peaks)")
        let first = try #require(near.firstIndex(of: peaks.near))
        let later = try #require(far.firstIndex(of: peaks.far))
        #expect(later > first, "\(first) \(later)")
        #expect(abs(far[first] - straight) < 0.02 && abs(far.last! - straight) < 0.02, "\(far)")
        #expect(zip(on, off).allSatisfy { $0.body == $1.body }, "the body's light changed")
    }

    /// At Turn Glint 0, and at Many Flocks 0, nothing runs and nothing is made; at 1 the same music runs it.
    @Test func atZeroNothingRuns() throws {
        for (lever, runs) in [(Tune.turnGlint, false), (.manyFlocks, false), (nil, true)] {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
            if let lever { made.tuning[lever] = 0 }
            made.follow(
                track: VisualizedTrack(title: "Glint", artist: "Test", genre: "Techno"), seed: 7)
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<120 {
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            #expect(made.swarmGrid.turnGlint.isMade == runs)
            #expect((made.direction?.turnGlint == 0) == !runs)
        }
    }
}
