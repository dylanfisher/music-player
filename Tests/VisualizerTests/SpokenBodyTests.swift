import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The body spoken word draws the flock into (ADR 0598), a force in the steer pass.
@Suite(.largeStack) struct SpokenBodyTests {
    /// On the GPU, in 4 s, the flock stands in the body, but for the few that take no part; the
    /// frame's amount of 0 leaves the uniforms with none.
    @Test func theFlockStandsInTheBody() throws {
        let sphere = FlockRenderer.sphereRadius
        var frame = SpokenWord.Frame()
        (frame.height, frame.radius) = (0.75, 0.45)
        func inside(amount: Float) throws -> Float {
            frame.amount = amount
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 16_384)
            renderer.tuning[.director] = 0
            renderer.tuning.holdFlockLevers()
            for _ in 0..<240 {
                try autoreleasepool {
                    var u = renderer.makeUniforms(
                        .untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
                    SpokenBodyShaders.encode(&u, frame, seenBy: nil)
                    if amount == 0 { #expect(u.spoken == (.zero, .zero)) }
                    let commands = try #require(renderer.makeCommandBuffer())
                    renderer.encodeStep(&u, on: commands)
                    commands.commit()
                    commands.waitUntilCompleted()
                }
            }
            let held = try renderer.readPositions().filter {
                let across = simd_length(SIMD2($0.x, $0.z)) / (frame.radius * sphere)
                return simd_length(SIMD2(across, $0.y / (frame.height * sphere))) < 1.4
            }
            return Float(held.count) / 16_384
        }
        let (off, on) = (try inside(amount: 0), try inside(amount: 1))
        #expect(on > 0.85 && on > off + 0.2, "\(off) in it with none, \(on) with it")
    }
}
