import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The voice's figure (99w4b, ADR 0321): a share of the particles gathers round the voice's
/// point by a force in the steer pass.
@Suite(.largeStack) struct VoiceGatherTests {
    /// On the GPU, with the point held still, the particles near it grow by about the
    /// figure's share of the flock, and at a weight of 0 by none. Fails if the steer pass
    /// leaves the pull out (`acceleration += voicePull(…)` dropped).
    @Test func aShareOfTheFlockGathersRoundTheVoice() throws {
        let count = 16_384
        let point = SIMD3<Float>(-0.4, 0.2, 0.1)
        func near(weight: Float) throws -> Int {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning.holdFlockLevers()
            for _ in 0..<240 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                    u.voice = SIMD4(point, weight)
                    u.voiceShape = SIMD4(
                        FlockVoiceShaders.core * FlockRenderer.sphereRadius, 0.2, 0, 0)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            let reach = 1.5 * FlockVoiceShaders.core * FlockRenderer.sphereRadius
            return try renderer.readPositions().filter {
                simd_distance(SIMD3($0.x, $0.y, $0.z), point) < reach
            }.count
        }
        let off = try near(weight: 0)
        let on = try near(weight: 1)
        let share = Float(on - off) / Float(count)
        #expect(share > FlockVoiceShaders.share / 2, "\(off) near with none, \(on) with the voice")
    }

    /// A sung voice reaches the steer pass's uniforms through the detector's features, the
    /// director and the panel: the uniform is the direction's point and its weight times
    /// Voice figure, and Voice figure at 0 leaves both lanes 0. Fails if the renderer leaves
    /// the panel's lever out (`point.w * lever` made `point.w`).
    @Test func aSungVoiceReachesTheUniformsThroughThePanel() throws {
        func play(figure: Double) throws -> (FlockUniforms, Direction) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 1_000)
            renderer.tuning[.voiceFigure] = figure
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.5), level: 0.5, onsets: .zero, isTapped: true)
            features.vocal = VocalFeatures(
                confidence: 0.9, pitchHz: 440, syllable: 0.6, vibrato: 0.4)
            var u = renderer.makeUniforms(features, dt: 1 / 30, headroom: 1, width: 160, height: 90)
            for _ in 0..<(8 * 30) {
                u = renderer.makeUniforms(features, dt: 1 / 30, headroom: 1, width: 160, height: 90)
            }
            return (u, try #require(renderer.direction))
        }
        let (u, direction) = try play(figure: 0.5)
        // The rest of its share is the part that reaches out (ADR 0599).
        #expect(direction.voice.w > 0.25, "\(direction.voice)")
        #expect(u.voice.w == direction.voice.w * 0.5)
        let point = SIMD3(direction.voice.x, direction.voice.y, direction.voice.z)
        #expect(SIMD3(u.voice.x, u.voice.y, u.voice.z) == point * FlockRenderer.sphereRadius)
        #expect(u.voiceShape.x > FlockVoiceShaders.core * FlockRenderer.sphereRadius)
        let off = try play(figure: 0).0
        #expect(off.voice == .zero && off.voiceShape == .zero)
    }
}
