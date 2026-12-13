import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The stereo image reaches the frame (ADR 0320).
@Suite(.largeStack) struct StereoVisualsTests {
    /// A wide mix panned left, through the director and the renderer: the orbs lean along the
    /// camera's right toward the left, and the spread is wider. At both levers' 0 the frame is
    /// the one a mono mix gives, to the bit.
    @Test func theStereoImageReachesTheOrbsAndTheSpread() throws {
        var mono = LiveFeatures(
            bands: SIMD16(repeating: 0.6), level: 0.6, onsets: .zero, isTapped: true)
        var wide = mono
        wide.stereo.pan = SIMD3(repeating: -1)
        wide.stereo.width = 0.9
        mono.stereo.width = 0
        func run(_ features: LiveFeatures, levers: Double) throws -> FlockRenderer {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 1_000)
            renderer.tuning[.stereoSpread] = levers
            renderer.tuning[.stereoOrbs] = levers
            for _ in 0..<40 {
                _ = renderer.makeUniforms(features, dt: 0.1, headroom: 1, width: 96, height: 54)
            }
            return renderer
        }
        let plain = try run(mono, levers: 1)
        let leaning = try run(wide, levers: 1)
        let right = leaning.cameraRight
        for (lean, still) in zip(leaning.orbs.orbs, plain.orbs.orbs) {
            let moved =
                SIMD3(lean.center.x, lean.center.y, lean.center.z)
                - SIMD3(still.center.x, still.center.y, still.center.z)
            #expect(simd_dot(moved, right) < -0.05, "\(moved) along \(right)")
        }
        let spread = try #require(leaning.direction?.spread)
        let plainSpread = try #require(plain.direction?.spread)
        #expect(spread > plainSpread, "\(spread) against \(plainSpread)")

        let off = try run(wide, levers: 0)
        #expect(off.orbs.orbs == plain.orbs.orbs)
        #expect(off.direction == plain.direction)
    }
}
