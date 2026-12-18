import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Ring Spread (`RingSpread`): the rings pull apart by their own spring in a pass after the
/// steer, and at 0 the pass doesn't run.
@Suite(.largeStack) struct RingSpreadTests {
    /// The rings of 4,096 particles with the director off and Ring Spread at `lever`, stepped
    /// `frames` times; `zeroed` sends the kernel a lane of 0 whatever the lever.
    static func rings(_ lever: Double, frames: Int = 300, zeroed: Bool = false) throws
        -> FlockRenderer
    {
        try FlockShapeTests.live(.rings, frames: frames, particles: 4096) {
            $0.tuning[.ringSpread] = lever
            if zeroed { $0.steerUniforms = { $0.lines.y = 0 } }
        }
    }

    /// At its most the lever steps the rings for 300 frames with every position finite and the
    /// flock moved from where it is at 0. Fails if the pass doesn't run or the widened spacing
    /// gives a NaN.
    @Test func atItsMostTheRingsPullApart() throws {
        let apart = try Self.rings(1)
        let plain = try Self.rings(0)
        #expect(try #require(apart.lastStep).lines.y == 1)
        let positions = try apart.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let moved = zip(positions, try plain.readPositions()).map {
            simd_length(SIMD3($0.0.x, $0.0.y, $0.0.z) - SIMD3($0.1.x, $0.1.y, $0.1.z))
        }
        #expect(moved.max()! > 1e-2, "\(moved.max()!)")
    }

    /// At 0 the lane is 0 and the rings step bit for bit as with the lever up and its lane
    /// zeroed on the way to the kernel: the lever reaches the picture only through it.
    @Test func atZeroTheRingsStepAsWithNone() throws {
        let off = try Self.rings(0, frames: 120)
        let zeroed = try Self.rings(1, frames: 120, zeroed: true)
        #expect(try #require(off.lastStep).lines.y == 0)
        #expect(try off.readPositions() == zeroed.readPositions())
    }
}
