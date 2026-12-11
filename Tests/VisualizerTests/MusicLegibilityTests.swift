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
                if variant < 0.5 {
                    let home = 0.7 * r * h.y.squareRoot() * SIMD2(cos(tau * h.w), sin(tau * h.w))
                    // Its place in its column, at the height it has fallen to, as the
                    // tunnel's is on its wall at the angle it is at.
                    let height = FlockMusicShapeTests.local(positions[id], step).x
                    points.append(world(SIMD3(height, home.x, home.y)))
                } else {
                    // The flight from the mouth under gravity and drag to the bottom.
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
        #expect(seen.placed > 0.85 && seen.filled > 0.9, "\(formation): \(seen)")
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
}
