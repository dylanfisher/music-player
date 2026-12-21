import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The melody's path (99v-c): a few percent of the particles gather round the place's lead's
/// note, by a force in the steer pass.
@Suite(.largeStack) struct MelodyPathTests {
    /// On the GPU, with the path's point held still, the particles within the path's ball of
    /// it grow by about the path's share of the flock, and at a weight of 0 by none. Fails if
    /// the steer pass leaves the pull out (`acceleration += melodyPathPull(…)` dropped).
    @Test func aShareOfTheFlockGathersRoundThePoint() throws {
        let count = 16_384
        let point = SIMD3<Float>(0.5, 0.3, 0)
        func near(weight: Float) throws -> Int {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning.holdFlockLevers()
            for _ in 0..<240 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                    u.melodyPath = SIMD4(point, weight)
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            let reach = 1.5 * FlockPathShaders.core * FlockRenderer.sphereRadius
            return try renderer.readPositions().filter {
                simd_distance(SIMD3($0.x, $0.y, $0.z), point) < reach
            }.count
        }
        let off = try near(weight: 0)
        let on = try near(weight: 1)
        let share = Float(on - off) / Float(count)
        #expect(share > FlockPathShaders.share / 2, "\(off) near with none, \(on) with the path")
    }

    /// The path reaches the steer pass's uniforms through the director, the lead voice and the
    /// panel: with a melody leading the place, the uniform is the direction's point and its
    /// weight times Melody path; Melody path or Lead voice at 0 leaves it 0. Fails if the
    /// renderer leaves the panel's lever out (`* base.float(.melodyPath)` dropped) or the
    /// director the place's pull (`place.pull` made 1 in `MelodyPath.target`).
    @Test func thePathReachesTheUniformsThroughTheLeadAndThePanel() throws {
        func play(path: Double, lead: Double) throws -> (FlockUniforms, Direction) {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 1_000)
            renderer.tuning[.melodyPath] = path
            renderer.tuning[.leadVoice] = lead
            var u = renderer.makeUniforms(
                .untapped, dt: 1 / 30, headroom: 1, width: 160, height: 90)
            for index in 1...(8 * 30) {
                let seconds = Double(index) / 30
                var features = DirectorTests.hard(seconds)
                features.melody = MelodyReading(
                    key: 64 + Float(Int(seconds * 3) % 5) * 2, confidence: 0.9)
                u = renderer.makeUniforms(features, dt: 1 / 30, headroom: 1, width: 160, height: 90)
            }
            return (u, try #require(renderer.direction))
        }
        let (u, direction) = try play(path: 0.5, lead: 1)
        #expect(direction.melodyPath.w > 0.5, "\(direction.melodyPath)")
        #expect(u.melodyPath.w == direction.melodyPath.w * 0.5)
        let point = SIMD3(direction.melodyPath.x, direction.melodyPath.y, direction.melodyPath.z)
        #expect(
            SIMD3(u.melodyPath.x, u.melodyPath.y, u.melodyPath.z) == point
                * FlockRenderer.sphereRadius)
        #expect(try play(path: 0, lead: 1).0.melodyPath.w == 0)
        #expect(try play(path: 1, lead: 0).0.melodyPath.w == 0)
    }
}
