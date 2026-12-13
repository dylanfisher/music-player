import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The camera's cuts and the melody's color (ADR 0250), on generated audio.
@Suite(.largeStack) struct CutsAndMelodyTests {
    /// A cut moves the camera but changes no particle's drawn size: the line's streak and the
    /// sprite's radius stay, and each particle's light.
    @Test func aCutChangesNoParticlesDrawnSize() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        let target = try renderer.makeTarget(width: 64, height: 48)
        func uniforms() throws -> FlockUniforms {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.quiet, dt: 1 / 60, headroom: 1,
                on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            return try #require(renderer.lastStep)
        }
        let before = try uniforms()
        renderer.cut = CameraCuts.Frame(angle: 2, elevation: 0.7, distance: 0.7, cut: true)
        let after = try uniforms()
        #expect(before.viewProjection != after.viewProjection)
        #expect(before.look.y == after.look.y && before.draw.y == after.draw.y)
        #expect(abs(before.look.x / after.look.x - 1) < 1e-4)
    }
}
