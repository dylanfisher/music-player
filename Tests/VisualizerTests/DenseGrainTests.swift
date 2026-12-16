import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// The grain at high counts (ADR 0407): past `FlockRenderer.grainCount` particles, the light
/// goes to that many of them and the rest are dimmer, the total kept; at the count or under,
/// nothing changes.
@Suite(.largeStack) struct DenseGrainTests {
    /// A renderer of `count` with the director off and the grain at `grain`, stepped and drawn
    /// a few frames; its particles' lights and its last frame's pixels.
    static func run(count: Int, grain: Double) throws -> (lights: [SIMD4<Float>], pixels: [Float]) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.denseGrain] = grain
        let target = try renderer.makeTarget(width: 320, height: 180)
        for _ in 0..<6 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: .untapped, dt: 1.0 / 120, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        return (try renderer.readLights(), try renderer.pixels(of: target))
    }

    /// At the grain's count the lights and the frame are the same bit for bit at its most as
    /// at 0. Mutation: the share taken against twice the count fails.
    @Test func atTheGrainsCountNothingChanges() throws {
        let count = Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, grain: 0)
        let on = try Self.run(count: count, grain: 1)
        #expect(off.lights == on.lights)
        #expect(off.pixels == on.pixels)
    }

    /// The panel's value reaches the steer kernel's light: at twice the count and the most, the
    /// half outside the share is dark and the total light is kept. Mutation: the value not
    /// written into the uniforms fails.
    @Test func pastItsCountTheLightGoesToTheShare() throws {
        let count = 2 * Int(FlockRenderer.grainCount)
        let even = try Self.run(count: count, grain: 0).lights
        let grained = try Self.run(count: count, grain: 1).lights
        func total(_ lights: [SIMD4<Float>]) -> Float {
            lights.reduce(0) { $0 + $1.x + $1.y + $1.z }
        }
        let dark = Float(grained.filter { $0.x + $0.y + $0.z == 0 }.count) / Float(count)
        let darkBefore = Float(even.filter { $0.x + $0.y + $0.z == 0 }.count) / Float(count)
        #expect(dark - darkBefore > 0.45 && dark - darkBefore < 0.55, "\(dark), \(darkBefore)")
        let ratio = total(grained) / total(even)
        #expect(ratio > 0.95 && ratio < 1.05, "\(ratio)")
    }
}
