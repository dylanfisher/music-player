import Foundation
import Metal
import TestSupport
import Testing

@testable import Choreography
@testable import Visualizer

/// Trails on a few particles only (ADR 0434), drawn: the tracers' streaks, the rest sharp.
@Suite(.serialized, .largeStack) struct TracerTests {
    /// A frame's lit pixels and its whole light.
    struct Drawn {
        var lit: Int
        var light: Float
    }

    /// The ceiling on one test's drawing, timed in its body, since a `timeLimit` counts the
    /// wait for `.largeStack`'s gate too.
    static let ceiling = Duration.seconds(60)

    /// 20,000 particles of a loud flock with the director off, their lines from one pixel to
    /// tens, dim, drawn at Tracers `tracers` for 20 frames with the same seed; `rasterizes` false
    /// takes the drawn lines Intel GPUs get.
    static func drawn(tracers: Double, rasterizes: Bool) throws -> Drawn {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.rasterizes = renderer.rasterizes && rasterizes
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.trails] = 0
        renderer.tuning[.slowTrails] = 0
        renderer.tuning[.tracers] = tracers
        // Dim, so the frame's light stays under the tone curve's knee and adds as drawn.
        renderer.tuning[.brightness] = Tune.brightness.range.lowerBound
        let target = try renderer.makeTarget(width: 1280, height: 720)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<20 {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        var drawn = Drawn(lit: 0, light: 0)
        for pixel in 0..<1280 * 720 {
            let sum = pixels[4 * pixel] + pixels[4 * pixel + 1] + pixels[4 * pixel + 2]
            drawn.light += sum
            if sum > 0 { drawn.lit += 1 }
        }
        return drawn
    }

    /// The slow trails are drawn for no more of the flock than the tracers, and for all the
    /// ambience asks with every particle a tracer. Mutation: the ambience's share alone draws
    /// 40% of the flock's trails at a tracers' share of 1%.
    @Test func theSlowTrailsTakeNoMoreThanTheTracers() {
        #expect(FlockTracerShaders.slowTrailShare(0.4, tracers: 0.01) == 0.01)
        #expect(FlockTracerShaders.slowTrailShare(0.004, tracers: 0.01) == 0.004)
        #expect(FlockTracerShaders.slowTrailShare(0.4, tracers: 1) == 0.4)
    }

    /// The uniform at a share of 1 draws every streak the directed length at its own light;
    /// under it, the rest at `Tracers.sharpFrames` and the tracers longer and brighter.
    /// Mutation: the uniform at 1 carrying the tracers' length and light.
    @Test func everyParticleATracerIsTheOldStreak() {
        #expect(FlockTracerShaders.uniform(share: 1) == SIMD4(1, 0, 1, 1))
        #expect(
            FlockTracerShaders.uniform(share: 0.02)
                == SIMD4(0.02, Tracers.sharpFrames, Tracers.longer, Tracers.light))
    }

    /// With no tracers every particle draws sharp: the frame lights well under the pixels its
    /// streaks light with every particle a tracer, as before, and holds the same light. At a
    /// share of 3% the tracers' lines add their extra light, `Tracers.light` times their own,
    /// and no more: the share the hash picks is the share asked for. On the tiles and on the
    /// drawn lines both. Mutations: `streakScale` keeping the directed streak for every
    /// particle lights as many pixels at 0 as at 1; `isTracer` false for all adds no light at
    /// 3%.
    @Test(arguments: [true, false]) func onlyTheTracersDrawTheirStreaks(rasterizes: Bool) throws {
        let took = try ContinuousClock().measure {
            let every = try Self.drawn(tracers: 1, rasterizes: rasterizes)
            let none = try Self.drawn(tracers: 0, rasterizes: rasterizes)
            let few = try Self.drawn(tracers: 0.03, rasterizes: rasterizes)
            #expect(every.lit > 20_000, "\(every)")
            #expect(Float(none.lit) < 0.7 * Float(every.lit), "\(none) against \(every)")
            #expect(abs(none.light / every.light - 1) < 0.03, "\(none) against \(every)")
            let added = few.light / none.light - 1
            let asked = 0.03 * (Tracers.light - 1)
            #expect(abs(added / asked - 1) < 0.25, "\(added) added, \(asked) asked, \(few)")
        }
        #expect(took < Self.ceiling, "took \(took)")
    }

    /// A tracer showing's tint (ADR 0500) colors the tracers' lines: 20,000 particles with
    /// the director on, held to 3% tracers in a whole showing, draw a redder frame tinted red
    /// than tinted green, and a greener one tinted green. Mutation: `tracerTint` returning the
    /// light as it is draws the two frames alike.
    @Test func aShowingsTintColorsTheTracers() throws {
        let took = try ContinuousClock().measure {
            func shares(hue: Float) throws -> SIMD3<Float> {
                let renderer = try FlockRenderer(
                    device: FlockRenderer.systemDevice(), particleCount: 20_000)
                renderer.tuning.silenceSwarm()
                renderer.tuning[.trails] = 0
                renderer.tuning[.slowTrails] = 0
                renderer.tuning[.brightness] = Tune.brightness.range.lowerBound
                renderer.directing = {
                    $0.tracers = 0.03
                    $0.tracerShowing = TracerShowing.Frame(
                        share: 1, longer: 1, light: 1, tint: 1, hue: hue)
                }
                let target = try renderer.makeTarget(width: 640, height: 360)
                let commands = try #require(renderer.makeCommandBuffer())
                for _ in 0..<20 {
                    renderer.encodeFrame(
                        into: target, features: FlockRendererTests.loud, dt: 1.0 / 60,
                        headroom: 1, on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                let pixels = try renderer.pixels(of: target)
                var sum = SIMD3<Float>.zero
                for pixel in 0..<640 * 360 {
                    sum += SIMD3(pixels[4 * pixel], pixels[4 * pixel + 1], pixels[4 * pixel + 2])
                }
                return sum / max(sum.x + sum.y + sum.z, 1e-6)
            }
            let red = try shares(hue: 0)
            let green = try shares(hue: 1.0 / 3)
            #expect(red.x > green.x + 0.02, "red \(red), green \(green)")
            #expect(green.y > red.y + 0.02, "red \(red), green \(green)")
        }
        #expect(took < Self.ceiling, "took \(took)")
    }
}
