import Testing
import simd

@testable import Visualizer

/// What the tile kernels draw for lines placed in pixels (ADR 0251).
@Suite(.serialized) struct TileLineTests {
    /// A slow trail's segment lays down light for the frame's time over the pixels it
    /// crosses: a particle that jumped, on a respawn or a takeover, adds no more than one that
    /// moved as far as a trail goes, and a longer segment isn't a trail.
    @Test func aJumpDepositsNoMoreTrailLightThanTheLongestTrail() throws {
        let harness = try TileHarness(width: 4096, height: 64)
        func light(_ pixels: Float) throws -> Float {
            try harness.run(
                .trails, lines: [(SIMD2(100, 32.2), SIMD2(100 + pixels, 32.2))], dt: 1
            ).total
        }
        let longest = try light(48)
        let jump = try light(2000)
        #expect(longest > 1, "\(longest)")
        #expect(jump <= longest * 1.01, "a jump of 2000 px laid \(jump) against \(longest)")
    }
}
