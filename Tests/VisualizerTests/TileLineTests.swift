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
        #expect(longest > 0.01, "\(longest)")
        #expect(jump <= longest * 1.01, "a jump of 2000 px laid \(jump) against \(longest)")
    }

    /// A particle's light is the same at every speed, through the one-pixel threshold, at any
    /// frame rate and wherever in its pixel it is: none lost, none doubled, and the threshold
    /// is a speed, so 60 and 120 fps are alike.
    @Test(arguments: [Float(1.0 / 60), Float(1.0 / 120)])
    func aParticlesLightIsContinuousThroughTheOnePixelThreshold(dt: Float) throws {
        let harness = try TileHarness(width: 256, height: 64)
        for speed in stride(from: Float(10), through: 400, by: 10) {
            let length = speed * dt
            for phase in 0..<6 {
                let from = SIMD2<Float>(20.1 + Float(phase) * 31.37, 20.3 + Float(phase) * 0.61)
                let light = try harness.run(
                    .particles, lines: [(from, from + SIMD2(length, length * 0.3))], dt: dt
                ).total
                #expect(abs(light - 1) < 0.03, "\(speed) px/s at \(dt) s, phase \(phase): \(light)")
            }
        }
    }

    /// A view whose clip w is the depth, so a point behind the eye has a negative w.
    static let perspective = simd_float4x4(
        columns: (
            SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 1), SIMD4(0, 0, 0, 0)
        ))

    /// A streak with one end behind the eye is drawn to where it leaves the view, in the tiles
    /// and as lines alike, not skipped by one of them.
    @Test func aStreakWithOneEndBehindTheEyeIsDrawnByBothPaths() throws {
        let harness = try TileHarness(width: 256, height: 64)
        let streak = [(from: SIMD4<Float>(0.3, 0.1, -2, 0.5), to: SIMD4<Float>(0.3, 0.1, 2, 0.5))]
        let tiled = try harness.run(
            .particles, world: streak, dt: 1.0 / 60, viewProjection: Self.perspective)
        let drawn = try harness.drawn(
            world: streak, dt: 1.0 / 60, viewProjection: Self.perspective)
        func lit(_ pixels: [Float]) -> Int {
            (0..<256 * 64).filter { pixels[4 * $0] > 0 }.count
        }
        #expect(lit(drawn.pixels) > 0, "the hardware drew nothing")
        #expect(lit(tiled.pixels) > 0, "the tiles drew nothing")
        #expect(
            abs(tiled.total - drawn.total) < 0.1 * drawn.total,
            "\(tiled.total) against \(drawn.total)")
    }
}
