import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// The focal shell's band (ADR 0417) from the director to the steer kernel's light.
@Suite(.largeStack) struct FocalBandTests {
    /// A renderer with the director on and Focal Shell at `lever`, stepped and drawn 30 frames;
    /// its last uniform's band and its particles' lights.
    static func run(lever: Double) throws -> (band: SIMD4<Float>, lights: [SIMD4<Float>]) {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        renderer.tuning[.focalShell] = lever
        let target = try renderer.makeTarget(width: 160, height: 90)
        for _ in 0..<30 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: .untapped, dt: 1.0 / 60, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        return (try #require(renderer.lastStep).focal, try renderer.readLights())
    }

    /// With Focal Shell up the band is drawn on the body the count measured, in front of the
    /// eye, with a width and a gain that keeps the total, and the lights change; at 0 there is
    /// none. Mutation: the renderer leaving the uniform at zero fails.
    @Test func theDirectorsBandReachesTheLight() throws {
        let off = try Self.run(lever: 0)
        let on = try Self.run(lever: 1)
        #expect(off.band == .zero)
        #expect(on.band.x > 0 && on.band.y > 0 && on.band.z > 0 && on.band.w >= 1, "\(on.band)")
        #expect(on.lights != off.lights)
    }
}
