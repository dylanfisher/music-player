import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The stereo image reaches the frame (ADR 0320).
@Suite(.largeStack) struct StereoVisualsTests {
    /// A wide mix panned left, through the director and the renderer: the orbs lean along the
    /// camera's right toward the left, and the spread is wider. At the stereo levers' 0 the
    /// frame is the one a mono mix gives, to the bit.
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
            renderer.tuning[.stereoSides] = levers
            // And the image shown in light, colour and the hits' sides (ADR 0444).
            for tune in [Tune.stereoLight, .stereoTone, .stereoHits] {
                renderer.tuning[tune] = levers
            }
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

    /// A wide mix panned hard left, on the GPU through the director and the renderer: with
    /// Stereo pulls the sides at 1 the flock's particles sit further left along the camera's
    /// right than at 0, and at 0, with the other two levers at 0 too, every particle is where
    /// a mono mix puts it, to the bit. Fails if the steer pass leaves the force out
    /// (`acceleration += stereoPull(…)` dropped).
    @Test func theSidesPullTheFlockTowardThePanAndAt0ChangeNothing() throws {
        var mono = LiveFeatures(
            bands: SIMD16(repeating: 0.6), level: 0.6, onsets: .zero, isTapped: true)
        mono.stereo.width = 0
        var wide = mono
        wide.stereo.pan = SIMD3(repeating: -1)
        wide.stereo.width = 0.9
        func run(_ features: LiveFeatures, sides: Double) throws -> (
            [SIMD4<Float>], SIMD3<Float>
        ) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 4_096)
            renderer.tuning[.stereoSpread] = 0
            renderer.tuning[.stereoOrbs] = 0
            renderer.tuning[.stereoSides] = sides
            for _ in 0..<120 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        features, dt: 1 / 30, headroom: 1, width: 64, height: 64)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            return (try renderer.readPositions(), renderer.cameraRight)
        }
        let (plain, _) = try run(mono, sides: 1)
        let (off, _) = try run(wide, sides: 0)
        #expect(off == plain)
        let (pulled, right) = try run(wide, sides: 1)
        func across(_ positions: [SIMD4<Float>]) -> Float {
            positions.map { simd_dot(SIMD3($0.x, $0.y, $0.z), right) }.reduce(0, +)
                / Float(positions.count)
        }
        #expect(
            across(pulled) < across(off) - 0.05 * FlockRenderer.sphereRadius,
            "\(across(pulled)) against \(across(off))")
    }
}
