import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Rule 16 for the audio-reactive shapes (ADR 0260, wave 2): each from its framing camera, as
/// `ShapeLegibilityTests` measures wave 1's. The shapes with places are measured against the
/// silhouette of their places; the flows against the figure their field or their flight draws:
/// the attractor's own orbit, integrated on the CPU, and the streams' columns or arcs. A
/// still names the shape when the held particles' light lies on that figure and fills it.
@Suite(.serialized) struct MusicLegibilityTests {
    /// The figure the flows draw, in world space, for `step`'s shape with the particles at
    /// `positions`.
    static func figure(_ step: FlockUniforms, positions: [SIMD4<Float>]) -> [SIMD3<Float>]? {
        let count = Int(step.shapeWeights.w * Float(positions.count))
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))!
        let variant = step.shapeKinds.y
        let r = step.shapeWeights.z
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        func world(_ local: SIMD3<Float>) -> SIMD3<Float> {
            local.x * a + local.y * b + local.z * c
        }
        switch kind {
        case .attractor:
            // Half as many points as the held particles, evenly along a long orbit from a
            // start that has settled onto it: the flow keeps its speed even, so the particles
            // spread evenly along the orbit too. They are a sample of it, not each a place of
            // its own as a shape's are, so the figure is drawn half as dense, where the orbit
            // passes often.
            var at = SIMD3<Float>(0.1, 0.2, 0.1) * r
            var points: [SIMD3<Float>] = []
            let (settle, steps) = (20_000, 400_000)
            let every = max(2 * steps / max(count, 1), 1)
            for index in 0..<(settle + steps) {
                let half = at + 0.001 * r * FlockMusicShapeTests.flow(variant, at, r: r)
                at += 0.002 * r * FlockMusicShapeTests.flow(variant, half, r: r)
                if index >= settle, (index - settle) % every == 0 { points.append(world(at)) }
            }
            return points
        case .fountain:
            // Rain, held back, has no figure: its drops' heights are only where they are.
            guard variant >= 0.5 else { return nil }
            var points: [SIMD3<Float>] = []
            let tau = 2 * Float.pi
            for id in 0..<count {
                let h = FlockShapeTests.numbers(UInt32(id))
                if let place = FlockMusicShapeTests.place(
                    kind, variant: variant, id: UInt32(id), step: step)
                {
                    points.append(world(place))
                    continue
                }
                let out = SIMD2(cos(tau * h.y), sin(tau * h.y))
                // The flight from the mouth under the shader's gravity and drag, which keep
                // their rate whatever the formation pull, to the bottom.
                var p = SIMD3(-0.85 * r, 0.05 * r * h.z.squareRoot() * out.x, 0)
                p.z = 0.05 * r * h.z.squareRoot() * out.y
                var v = SIMD3(r * (1.4 + 0.3 * h.w), 0.25 * r * out.x, 0.25 * r * out.y)
                let dt: Float = 1.0 / 60
                while p.x >= -0.9 * r && points.count < 40 * count {
                    v += (SIMD3(-1.2 * r, 0, 0) - 0.2 * v) * dt
                    p += v * dt
                    points.append(world(p))
                }
            }
            return points
        default:
            return nil
        }
    }

    /// The share of the rain's stream light whose streak on the screen runs within 20° of the
    /// axis's, the streaks a still shows as rain.
    static func falling(_ renderer: FlockRenderer, _ step: FlockUniforms) throws -> Float {
        let positions = try renderer.readPositions()
        let velocities = try renderer.readVelocities()
        let lights = try renderer.readLights()
        let vp = step.viewProjection
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        func screen(_ p: SIMD3<Float>) -> SIMD2<Float> {
            let clip = vp * SIMD4(p, 1)
            return SIMD2(clip.x, clip.y) / max(clip.w, 1e-4)
        }
        var (along, total) = (Float(0), Float(0))
        let held = Int((step.shapeWeights.w * Float(positions.count)).rounded(.up))
        for id in 0..<held where FlockShapeTests.numbers(UInt32(id)).x < step.shapeExtra.z {
            let p = SIMD3(positions[id].x, positions[id].y, positions[id].z)
            let v = SIMD3(velocities[id].x, velocities[id].y, velocities[id].z)
            let streak = screen(p) - screen(p - 0.05 * v)
            let axis = screen(p) - screen(p - 0.05 * a)
            guard simd_length(streak) > 1e-6, simd_length(axis) > 1e-6 else { continue }
            let light = max(lights[id].x, lights[id].y, lights[id].z)
            total += light
            let cosine = abs(simd_dot(simd_normalize(streak), simd_normalize(axis)))
            if cosine > cos(Float.pi / 9) { along += light }
        }
        return along / max(total, 1e-6)
    }

    /// The shell a nova is measured at: 0.6, halfway out, where its fall spends a beat.
    static let novaShell: Float = 0.6

    /// A nova's shell held at `novaShell`, with the light its cover then has.
    static func fullNova(_ u: inout FlockUniforms) {
        u.shapeExtra.x = novaShell
        u.shapeLook.y = ShapeKind.nova.light(share: u.shapeWeights.w, nova: novaShell)
    }

    /// An attractor at the speed a middling intensity gives it: at rest, in 10 s, its
    /// particles have gone round it only once or twice.
    static func typicalFlow(_ u: inout FlockUniforms) {
        u.shapeExtra.y = ShapeMusic.attractorSpeed + 0.5 * ShapeMusic.attractorPerIntensity
    }

    /// The landscape's bands, for its stills.
    static func banded(_ renderer: FlockRenderer) {
        renderer.steerUniforms = { u in
            let p = FlockMusicShapeTests.pattern
            u.shapeBands = (
                p.lowHalf.lowHalf, p.lowHalf.highHalf, p.highHalf.lowHalf, p.highHalf.highHalf
            )
        }
    }

    /// Each audio-reactive shape from its framing camera at 65,536 particles: the light of
    /// the particles it holds lies on its figure, which they fill, and, but for cymatics'
    /// plate seen face-on, its near half is lit over its far. A soak test: seven shapes of
    /// 600 drawn frames.
    @Test(.soak, arguments: FlockMusicShapeTests.shapes)
    func eachShapeReadsFromItsFramingCamera(_ formation: Formation) throws {
        // A flow takes longer to settle onto its figure than a spring to its place.
        let frames = formation == .attractor ? 1200 : 600
        let (renderer, target) = try ShapeLegibilityTests.shown(formation, frames: frames) {
            if formation == .landscape { Self.banded($0) }
            // A nova bursting, the moment that names it.
            if formation == .nova { $0.steerUniforms = Self.fullNova }
            if formation == .attractor { $0.steerUniforms = Self.typicalFlow }
        }
        var step = try #require(renderer.lastStep)
        if formation == .nova { Self.fullNova(&step) }
        if formation == .attractor { Self.typicalFlow(&step) }
        if formation == .landscape {
            let p = FlockMusicShapeTests.pattern
            step.shapeBands = (
                p.lowHalf.lowHalf, p.lowHalf.highHalf, p.highHalf.lowHalf, p.highHalf.highHalf
            )
        }
        let seen = try ShapeLegibilityTests.measure(
            renderer, target, name: "seen-\(formation)",
            silhouette: Self.figure(step, positions: try renderer.readPositions()), step: step)
        print("SEEN \(formation) \(seen)")
        #expect(seen.placed > 0.85, "\(formation): \(seen)")
        let filled = { #expect(seen.filled > 0.9, "\(formation): \(seen)") }
        if Formation.awaitingOrganicPass.contains(formation) {
            withKnownIssue("\(formation)'s flow doesn't fill its figure (the organic pass)") {
                filled()
            }
        } else {
            filled()
        }
        if formation != .cymatics {
            #expect((seen.depth ?? 0) > 1.6, "\(formation): \(seen)")
        }
    }

    /// Rain, seen from its framing camera: its drops streak down along the axis.
    /// A soak test: 600 drawn frames.
    @Test(.soak) func rainStreaksDown() throws {
        let (renderer, _) = try ShapeLegibilityTests.shown(.fountain) {
            $0.steerUniforms = { $0.shapeKinds.y = 0 }
        }
        var step = try #require(renderer.lastStep)
        step.shapeKinds.y = 0
        let falling = try Self.falling(renderer, step)
        #expect(falling > 0.8, "\(falling) of the rain's streaks fall along the axis")
    }

    /// The share of `pixels` white in every channel, as the corpus tool's luma white share
    /// counts them (the flat white or pastel cores the critics saw), not a saturated color
    /// with one channel near white.
    static func lumaWhiteShare(_ pixels: [Float]) -> Float {
        var count = 0
        for index in Swift.stride(from: 0, to: pixels.count, by: 4)
        where min(pixels[index], pixels[index + 1], pixels[index + 2]) >= LightCeiling.nearWhite {
            count += 1
        }
        return Float(count) / Float(max(pixels.count / 4, 1))
    }

    /// The fog figure and luma white share of `formation` at 2 million particles and 1920 by 1080,
    /// from its framing camera with the director on, after 8 s of hard or calm music.
    static func fogAndWhite(_ formation: Formation, hard: Bool) throws -> (
        fog: Double, white: Float
    ) {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        made.tuning[.cameraOrbit] = 0
        made.cameraElevation = 0.35
        if formation == .landscape { Self.banded(made) }
        let target = try made.makeTarget(width: 1920, height: 1080)
        var shaping = AudioShaping()
        for frame in 0..<480 {
            try autoreleasepool {
                let seconds = Double(frame) / 60
                let live = hard ? DirectorTests.hard(seconds) : DirectorTests.ambient(seconds)
                let features = shaping.features(
                    live: live, mode: .live, smoothingSeconds: 0.3, dt: 1.0 / 60)
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: target, features: features, dt: 1.0 / 60, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        let pixels = try made.pixels(of: target)
        let fog = Fog.of(pixels: pixels, width: 1920, height: 1080)
        let white = Self.lumaWhiteShare(pixels)
        print(
            String(
                format: "FOG %@ %@ fog %.3f white %.4f", formation.rawValue,
                hard ? "hard" : "calm", fog, white))
        if let stills = ShapeLegibilityTests.stills {
            try FileManager.default.createDirectory(at: stills, withIntermediateDirectories: true)
            try StillImage.writePNG(
                StillImage.image(pixels, width: 1920, height: 1080),
                to: stills.appendingPathComponent("fog-\(formation)-\(hard ? "hard" : "calm").png"))
        }
        return (fog, white)
    }

    /// Each audio-reactive shape on hard and on calm music, as `fogAndWhite` renders it, but
    /// the ones a hard track never gets on hard: the fog figure stays in the scorecard's band,
    /// 0 to 0.2, and the frame has no flat white core, its luma white share no more than the
    /// sphere's on the same music and 0.02. A soak test: two runs of up to eight renders of
    /// 480 frames at 2 million.
    @Test(.soak, arguments: [true, false])
    func eachShapeHasNoFogAndNoWhiteCore(hard: Bool) throws {
        let sphere = try Self.fogAndWhite(.sphere, hard: hard)
        for formation in FlockMusicShapeTests.shapes
        where !(hard && Formation.calm.contains(formation)) {
            let seen = try Self.fogAndWhite(formation, hard: hard)
            let music = hard ? "hard" : "calm"
            #expect(seen.fog <= 0.2, "\(formation) \(music): fog \(seen.fog)")
            #expect(
                seen.white <= sphere.white + 0.02,
                "\(formation) \(music): white \(seen.white), the sphere's \(sphere.white)")
        }
    }
}
