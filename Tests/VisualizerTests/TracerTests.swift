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
    /// takes the drawn lines Intel GPUs get. From `pose`, or the camera's own.
    static func drawn(
        tracers: Double, rasterizes: Bool, from pose: CameraRig.Pose? = nil
    ) throws -> Drawn {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.rasterizes = renderer.rasterizes && rasterizes
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.trails] = 0
        renderer.tuning[.slowTrails] = 0
        renderer.tuning[.tracers] = tracers
        renderer.pinnedPose = pose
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

    /// The slow trails' accumulator is made half a second into a window, before any trail asks for
    /// it, and the first trail draws into that one (ADR 0623): made on that frame, it held it up.
    @Test func theTrailsHaveTheirRoomBeforeTheFirst() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        try #require(renderer.rasterizes)
        renderer.tuning[.director] = 0
        renderer.ambience = Ambience.Frame()
        let target = try renderer.makeTarget(width: 480, height: 270)
        func draw(_ frames: Int) throws {
            let commands = try #require(renderer.makeCommandBuffer())
            for _ in 0..<frames {
                renderer.encodeFrame(
                    into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                    on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
        try draw(29)
        #expect(renderer.slowTrailsRaster == nil)
        try draw(1)
        let room = try #require(renderer.slowTrailsRaster)
        renderer.ambience.trail = 1
        renderer.ambience.trailShare = 0.5
        try draw(2)
        #expect(renderer.slowTrailsRaster === room && !renderer.slowTrailsClear)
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

    /// A sharp particle draws as a point close up too, where half a frame of its motion spans
    /// tens of pixels: from 0.45 its streak is under two fifths as long on the screen as from
    /// `Tracers.sharpFrom`, past which it is as it was, and a tracer's is the same at any
    /// distance. Fails if the streak's length on the screen grows as the particle comes nearer.
    @Test func aNearSharpParticleDrawsShort() throws {
        let harness = try SwarmHarness()
        let probe = """
            kernel void probeStreakScale(constant FlockUniforms &u [[buffer(0)]],
                                         constant float2 *asked [[buffer(1)]],
                                         device float *out [[buffer(2)]],
                                         uint id [[thread_position_in_grid]]) {
                out[id] = streakScale(half3(0.5h), asked[id].x, asked[id].y, u).frames;
            }
            """
        let library = try harness.device.makeLibrary(
            source: FlockShaders.source + probe,
            options: FlockPipelines.compileOptions(accents: false))
        /// The frames each of 1,000 particles' streaks span, `depth` from the eye.
        func frames(_ share: Float, _ depth: Float) throws -> [Float] {
            var uniforms = harness.uniforms()
            uniforms.look.y = 2
            uniforms.tracers = FlockTracerShaders.uniform(share: share)
            let asked = try harness.buffer((0..<1000).map { SIMD2(Float($0) / 1000, depth) })
            let out = try harness.buffer([Float](repeating: 0, count: 1000))
            let pipeline = try harness.device.makeComputePipelineState(
                function: FlockRenderer.function("probeStreakScale", in: library))
            let commands = try #require(harness.queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(asked, offset: 0, index: 1)
            encoder.setBuffer(out, offset: 0, index: 2)
            encoder.dispatchThreads(
                MTLSize(width: 1000, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            return Array(
                UnsafeBufferPointer(
                    start: out.contents().bindMemory(to: Float.self, capacity: 1000), count: 1000))
        }
        let (near, from, far) = (Float(0.45), Tracers.sharpFrom, Float(3))
        let (close, edge) = (try frames(0, near), try frames(0, from))
        #expect(edge == (try frames(0, far)) && edge.allSatisfy { $0 == Tracers.sharpFrames / 2 })
        // On the screen a length goes as one over the distance.
        #expect(zip(close, edge).allSatisfy { $0 / near < 0.4 * $1 / from }, "\(close[0])")
        #expect(try frames(1, near) == frames(1, far))
        let mixed = (try frames(0.5, near), try frames(0.5, far))
        #expect(zip(mixed.0, mixed.1).filter { $0 == $1 }.count > 400)
    }

    /// From close up, sharp particles hold the light their streaks would. Fails if shortening
    /// a near streak adds or loses light.
    @Test func aNearSharpFlockKeepsItsLight() throws {
        let pose = ChainStrips.pose(at: 0.9, from: .zero)
        let every = try Self.drawn(tracers: 1, rasterizes: true, from: pose)
        let none = try Self.drawn(tracers: 0, rasterizes: true, from: pose)
        print("near: \(none) sharp, \(every) with every particle a tracer")
        #expect(Float(none.lit) < 0.5 * Float(every.lit), "\(none) against \(every)")
        #expect(abs(none.light / every.light - 1) < 0.05, "\(none) against \(every)")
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
