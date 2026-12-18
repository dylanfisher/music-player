import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A flock that holds itself (item 27, slice 2): the director's frame, the field's level, and
/// the steer pass at Self-held 0 and above it.
@Suite(.largeStack) struct SelfHeldTests {
    static let step: Float = 1.0 / 60

    /// The frame is none at Self-held 0 and under a whole takeover, the share given way by the
    /// held share, and the range Hold Range's times 1.25 on the calmest music and 0.75 on the
    /// fastest; the level is the range's cells' log2, 0 at a cell or less, 5 at most.
    @Test func theFrameAndItsLevel() {
        #expect(SelfHold.frame(lever: 0, range: 0.6, pace: 0.5, held: 0) == .none)
        #expect(SelfHold.frame(lever: 1, range: 0.6, pace: 0.5, held: 1) == .none)
        #expect(
            SelfHold.frame(lever: 0.8, range: 0.4, pace: 0, held: 0.5)
                == SelfHold.Frame(share: 0.4, range: 0.5))
        #expect(SelfHold.frame(lever: 1, range: 0.4, pace: 1, held: 0).range == 0.3)
        #expect(SelfHeld.level(range: 0.4) == 3)
        #expect(SelfHeld.level(range: 0.01) == 0)
        #expect(SelfHeld.level(range: 100) == SelfHeld.topLevel)
        #expect(SelfHeld.uniform(nil) == .zero && SelfHeld.uniform(SelfHold.Frame.none) == .zero)
    }

    /// Two hundred directed frames at 2k particles: at Self-held 0 the flock moves bit for
    /// bit as with Hold Range moved, so the range reaches nothing at 0, and the lane is 0; at
    /// Self-held 1 the lane takes it, nothing is NaN, and the flock goes elsewhere. Fails if
    /// the renderer leaves the director's frame out of the lane, or the steer pass reads it at 0.
    @Test func atZeroNothingChangesAndAboveItTheFlockHoldsItself() throws {
        func run(_ held: Double, range: Double) throws -> (
            positions: [SIMD3<Float>], lane: SIMD4<Float>
        ) {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 2048)
            made.tuning[.director] = 1
            made.tuning[.selfHeld] = held
            made.tuning[.holdRange] = range
            var lane = SIMD4<Float>.zero
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<200 {
                made.encodeStep(
                    features: HitTravelTests.features(frame), dt: Self.step, on: commands)
                let step = try #require(made.lastStep)
                if step.selfHold.x > lane.x { lane = step.selfHold }
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            return (try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }, lane)
        }
        let off = try run(0, range: 0.6)
        let moved = try run(0, range: 1.4)
        #expect(off.lane == .zero && moved.lane == .zero)
        #expect(off.positions == moved.positions)
        let held = try run(1, range: 0.6)
        #expect(held.lane.x == 1 && held.lane.y > 0, "lane \(held.lane)")
        #expect(held.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let apart = zip(held.positions, off.positions).filter { simd_distance($0, $1) > 0.05 }
        #expect(apart.count > held.positions.count / 4, "\(apart.count) moved apart")
    }
}
