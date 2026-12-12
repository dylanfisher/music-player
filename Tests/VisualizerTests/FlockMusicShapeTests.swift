import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The audio-reactive shapes on the GPU (ADR 0260, wave 2): each takes the particles its Shape
/// Share holds to its figure or along its flow from noise, and a change of cymatics' mode or
/// of the attractor's type moves the flock without a jump.
@Suite(.serialized) struct FlockMusicShapeTests {
    static let shapes: [Formation] = [
        .cymatics, .waveTerrain, .landscape, .attractor, .nova, .fountain, .subFlocks,
    ]

    /// The shader's `shapeModes`.
    static let modes: [SIMD2<Float>] = [
        [1, 2], [1, 3], [2, 3], [1, 4], [2, 5], [3, 4], [1, 5], [3, 5], [2, 7], [4, 5], [3, 7],
        [5, 6],
    ]

    /// The shader's `shapeChladni`: the plate's figure at `q` and its gradient.
    static func chladni(_ q: SIMD2<Float>, _ mode: SIMD2<Float>) -> (Float, SIMD2<Float>) {
        let a = Float.pi * mode.x * q
        let b = Float.pi * mode.y * q
        let f = cos(a.x) * cos(b.y) - cos(b.x) * cos(a.y)
        let gradient =
            Float.pi
            * SIMD2(
                -mode.x * sin(a.x) * cos(b.y) + mode.y * sin(b.x) * cos(a.y),
                -mode.y * cos(a.x) * sin(b.y) + mode.x * cos(b.x) * sin(a.y))
        return (f, gradient)
    }

    /// The shader's `shapeRing`: a place on one of `rings` rings, and the ring.
    static func ring(_ h: SIMD2<Float>, _ r: Float, rings: Float) -> (SIMD2<Float>, Int) {
        let ring = min((h.y.squareRoot() * rings).rounded(.down), rings - 1)
        return (r * (ring + 0.5) / rings * SIMD2(cos(2 * .pi * h.x), sin(2 * .pi * h.x)), Int(ring))
    }

    /// The 16 bands of `u`.
    static func bands(_ u: FlockUniforms) -> [Float] {
        let b = u.shapeBands
        return [b.0, b.1, b.2, b.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }
    }

    /// The landscape's height at `radius` from its axis: its ring's band's.
    static func band(radius: Float, _ r: Float, _ u: FlockUniforms) -> Float {
        r * (-0.25 + 0.6 * bands(u)[min(Int(radius / r * 16), 15)])
    }

    /// The six sub-flocks' centers of `u`.
    static func centers(_ u: FlockUniforms) -> [SIMD4<Float>] {
        let c = u.shapeCenters
        return [c.0, c.1, c.2, c.3, c.4, c.5]
    }

    /// A Swift mirror of `shapeMusicDelta`'s places, in the frame of the axis, for particle
    /// `id` with `step`'s uniforms; nil for a flow's particle, which has no place.
    static func place(
        _ kind: ShapeKind, variant: Float, id: UInt32, step u: FlockUniforms
    ) -> SIMD3<Float>? {
        let h = FlockShapeTests.numbers(id)
        let r = u.shapeWeights.z
        let tau = 2 * Float.pi
        switch kind {
        case .cymatics:
            let mode = modes[min(max(Int(variant + 0.5), 0), 11)]
            var q = 0.95 * (2 * SIMD2(h.x, h.y) - 1)
            for _ in 0..<6 {
                let (f, gradient) = chladni(q, mode)
                let move = f * gradient / max(simd_dot(gradient, gradient), 1e-3)
                let far = simd_length(move)
                q = simd_clamp(
                    q - move * min(1, 0.15 / max(far, 1e-6)), SIMD2(repeating: -1),
                    SIMD2(repeating: 1))
            }
            return SIMD3(0, r * q.x, r * q.y)
        case .waveTerrain:
            let (at, _) = ring(SIMD2(h.x, h.y), r, rings: 12)
            return SIMD3(terrain(at, u), at.x, at.y)
        case .landscape:
            let (at, index) = ring(SIMD2(h.x, h.y), r, rings: 16)
            return SIMD3(r * (-0.25 + 0.6 * bands(u)[index]), at.x, at.y)
        case .nova:
            let z = 2 * h.x - 1
            let phi = tau * h.y
            let s = max(1 - z * z, 0).squareRoot()
            let (rest, full) = ShapeKind.novaRadii
            return r * (rest + (full - rest) * u.shapeExtra.x) * (0.9 + 0.2 * h.z)
                * SIMD3(z, s * cos(phi), s * sin(phi))
        case .fountain:
            guard h.x >= u.shapeExtra.z else { return nil }
            let home = 0.7 * r * h.y.squareRoot() * SIMD2(cos(tau * h.w), sin(tau * h.w))
            return SIMD3(r * (variant < 0.5 ? 0.85 : -0.9) + 0.06 * r * (h.z - 0.5), home.x, home.y)
        case .subFlocks:
            let center = centers(u)[min(Int(h.w * 6), 5)]
            let z = 2 * h.x - 1
            let phi = tau * h.y
            let s = max(1 - z * z, 0).squareRoot()
            let out = SIMD3(z, s * cos(phi), s * sin(phi))
            return r * (SIMD3(center.x, center.y, center.z) + center.w * pow(h.z, 1.0 / 3) * out)
        default:
            return nil
        }
    }

    /// The wave terrain's height at `at` across the axis.
    static func terrain(_ at: SIMD2<Float>, _ u: FlockUniforms) -> Float {
        let r = u.shapeWeights.z
        let a = r * (0.06 + 0.22 * u.shapeExtra.w)
        let k = 2 * Float.pi / (0.8 * r)
        return a
            * (sin(k * at.x - u.shapeParams.x) + 0.6 * sin(0.7 * k * at.y + 1.3 * u.shapeParams.x))
    }

    /// The shader's attractor field at `local`, in the frame of the axis, as a unit way.
    static func flow(_ variant: Float, _ local: SIMD3<Float>, r: Float) -> SIMD3<Float> {
        let frame: SIMD4<Float> =
            variant < 0.5 ? [28, 0, 0, 25] : [1.6, 0, 0, 0.7]
        let q = SIMD3(local.y, local.z, local.x) * (frame.x / r) + SIMD3(frame.y, frame.z, frame.w)
        let f: SIMD3<Float>
        if variant < 0.5 {
            f = SIMD3(10 * (q.y - q.x), q.x * (28 - q.z) - q.y, q.x * q.y - 8 / 3 * q.z)
        } else {
            let zb = q.z - 0.7
            f = SIMD3(
                zb * q.x - 3.5 * q.y, 3.5 * q.x + zb * q.y,
                0.6 + 0.95 * q.z - q.z * q.z * q.z / 3 - (q.x * q.x + q.y * q.y) * (1 + 0.25 * q.z)
                    + 0.1 * q.z * q.x * q.x * q.x)
        }
        return simd_normalize(SIMD3(f.z, f.x, f.y))
    }

    /// `point` in the frame of `step`'s axis.
    static func local(_ point: SIMD4<Float>, _ step: FlockUniforms) -> SIMD3<Float> {
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        let p = SIMD3(point.x, point.y, point.z)
        return SIMD3(simd_dot(p, a), simd_dot(p, b), simd_dot(p, c))
    }

    /// The held particles' mean distance from their places, for those with one.
    static func offPlace(_ positions: [SIMD4<Float>], _ step: FlockUniforms) -> Float {
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))!
        var (sum, count) = (Float(0), 0)
        for (id, position) in FlockShapeTests.held(positions, step).enumerated() {
            guard
                let wanted = place(
                    kind, variant: step.shapeKinds.y, id: UInt32(id), step: step)
            else { continue }
            sum += simd_distance(local(position, step), wanted)
            count += 1
        }
        return sum / Float(max(count, 1))
    }

    /// Cymatics: the held particles' mean |f| at their own place on the plate, over those
    /// near it.
    static func onLines(_ positions: [SIMD4<Float>], _ step: FlockUniforms) -> Float {
        let mode = modes[Int(step.shapeKinds.y + 0.5)]
        let r = step.shapeWeights.z
        var (sum, count) = (Float(0), 0)
        for position in FlockShapeTests.held(positions, step) {
            let at = local(position, step)
            let q = SIMD2(at.y, at.z) / r
            guard abs(at.x) < 0.2 * r, abs(q.x) <= 1, abs(q.y) <= 1 else { continue }
            sum += abs(chladni(q, mode).0)
            count += 1
        }
        return sum / Float(max(count, 1))
    }

    /// A terrain: the held particles' mean |x − h| at their own place across the axis.
    static func offTerrain(_ positions: [SIMD4<Float>], _ step: FlockUniforms) -> Float {
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))!
        let r = step.shapeWeights.z
        let held = FlockShapeTests.held(positions, step)
        var sum: Float = 0
        for position in held {
            let at = local(position, step)
            let height =
                kind == .waveTerrain
                ? terrain(SIMD2(at.y, at.z), step)
                : band(radius: simd_length(SIMD2(at.y, at.z)), r, step)
            sum += abs(at.x - height)
        }
        return sum / Float(held.count)
    }

    /// A band pattern for the landscape's test: a ramp with a peak.
    static let pattern: SIMD16<Float> = [
        0.2, 0.4, 0.7, 0.9, 0.6, 0.4, 0.3, 0.3, 0.4, 0.5, 0.5, 0.4, 0.3, 0.2, 0.1, 0.1,
    ]

    /// `formation` held as the app steps it with the director off, its bands set for a
    /// landscape.
    static func live(_ formation: Formation, frames: Int = 600) throws -> FlockRenderer {
        try FlockShapeTests.live(formation, frames: frames) { renderer in
            guard formation == .landscape else { return }
            renderer.steerUniforms = { u in
                let p = pattern
                u.shapeBands = (
                    p.lowHalf.lowHalf, p.lowHalf.highHalf, p.highHalf.lowHalf, p.highHalf.highHalf
                )
            }
        }
    }

    /// The Fountain Jet lever (ADR 0283) reaches the steer kernel: with the director on, which
    /// can override any tune, the steer pass's uniforms carry the panel's value, and the kernel
    /// moves the fountain's flock differently at 0 and at 1.
    @Test func theFountainJetLeverReachesTheKernel() throws {
        let directed = try FlockShapeTests.live(.fountain, frames: 3, particles: 1024) {
            $0.tuning[.director] = 1
            $0.follow(track: OrganicStills.track("hard"), seed: 7)
            $0.tuning[.fountainJet] = 0.37
        }
        #expect(try #require(directed.lastStep).fountain.x == 0.37)
        let made = try [0.0, 1.0].map { lever in
            try FlockShapeTests.live(.fountain, frames: 30, particles: 4_096) {
                $0.tuning[.fountainJet] = lever
            }
        }
        #expect(try #require(made[1].lastStep).shapeKinds.y == 1)
        #expect(
            OrganicShapeTests.farthest(try made[0].readPositions(), try made[1].readPositions())
                > 1e-3)
    }

    /// The share of `positions` that `step`'s camera puts within `half` of the frame's half
    /// width and height from its middle: 1 is the whole frame.
    static func inFrame(_ positions: [SIMD4<Float>], _ step: FlockUniforms, half: Float = 1)
        -> Float
    {
        let inside = positions.filter { p in
            let clip = step.viewProjection * SIMD4(p.x, p.y, p.z, 1)
            return clip.w > 1e-4 && max(abs(clip.x), abs(clip.y)) <= half * clip.w
        }.count
        return Float(inside) / Float(max(positions.count, 1))
    }

    /// The jets (ADR 0283) of the longest draw, which reach past the flock's bound, stay in the
    /// frame of the camera that frames them, clear of its edges: from 4 s, as they grow, to
    /// 10 s in, nearly all the flock is in the frame's middle half, and by 10 s a tenth of it
    /// is out along the axis past 1.2 shape radii.
    @Test func theFountainJetStaysInFrame() throws {
        let seed = try FountainStills.seed(FountainStills.styles[0].1)
        let made = try FlockShapeTests.live(.fountain, frames: 240, particles: 16_384) {
            $0.follow(track: OrganicStills.track("hard"), seed: seed)
            $0.tuning[.fountainJet] = 1
        }
        var (whole, middle, out) = (Float(1), Float(1), Float(0))
        for _ in 0..<7 {
            let step = try #require(made.lastStep)
            #expect(step.fountain.x == 1 && step.shapeKinds.y == 1)
            let positions = try made.readPositions()
            whole = min(whole, Self.inFrame(positions, step))
            middle = min(middle, Self.inFrame(positions, step, half: 0.5))
            let r = step.shapeWeights.z
            out =
                Float(positions.filter { abs(Self.local($0, step).x) > 1.2 * r }.count)
                / Float(positions.count)
            try OrganicShapeTests.step(made, frames: 60)
        }
        print("JET IN FRAME whole \(whole) middle half \(middle) out along the axis \(out)")
        #expect(out >= 0.1, "\(out) of the flock out along the axis")
        #expect(whole >= 0.99 && middle >= 0.9, "\(whole) in frame, \(middle) in its middle half")
    }

    /// The same measure on ribbons held to nothing, as the bound's other half.
    static func ribbons(_ measure: ([SIMD4<Float>], FlockUniforms) -> Float, _ step: FlockUniforms)
        throws -> Float
    {
        measure(try FlockShapeTests.live(.ribbons).readPositions(), step)
    }

    /// Each audio-reactive shape takes the particles its Shape Share holds from noise to its
    /// figure in 600 frames at full pull, or along its flow, measured against the ribbons'.
    /// A soak test: seven formations of 600 frames.
    @Test(.soak, arguments: shapes.filter { $0 != .fountain })
    func eachShapeTakesTheFlockToItsFigure(_ formation: Formation) throws {
        let renderer = try Self.live(formation)
        var step = try #require(renderer.lastStep)
        if formation == .landscape {
            let p = Self.pattern
            step.shapeBands = (
                p.lowHalf.lowHalf, p.lowHalf.highHalf, p.highHalf.lowHalf, p.highHalf.highHalf
            )
        }
        let positions = try renderer.readPositions()
        let r = step.shapeWeights.z
        #expect(ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5)) == formation.shapeKind)
        switch formation {
        case .cymatics:
            let off = Self.onLines(positions, step)
            let ribbons = try Self.ribbons(Self.onLines, step)
            print("FIGURE cymatics |f| \(off) ribbons \(ribbons)")
            #expect(off < 0.15 && off < 0.5 * ribbons, "\(off) against \(ribbons)")
        case .waveTerrain, .landscape:
            let off = Self.offTerrain(positions, step)
            let ribbons = try Self.ribbons(Self.offTerrain, step)
            print("FIGURE \(formation) \(off / r) R ribbons \(ribbons / r) R")
            #expect(off < 0.1 * r && off < 0.5 * ribbons, "\(off / r) R against \(ribbons / r)")
        case .attractor:
            let velocities = FlockShapeTests.held(try renderer.readVelocities(), step)
            let held = FlockShapeTests.held(positions, step)
            var (cosine, inside) = (Float(0), 0)
            for (position, velocity) in zip(held, velocities) {
                let at = Self.local(position, step)
                let v = Self.local(velocity, step)
                cosine += simd_dot(simd_normalize(v), Self.flow(step.shapeKinds.y, at, r: r))
                if simd_length(at) < 1.2 * r { inside += 1 }
            }
            cosine /= Float(held.count)
            let within = Float(inside) / Float(held.count)
            print("FIGURE attractor cosine \(cosine) within \(within)")
            #expect(cosine > 0.7 && within >= 0.95, "\(cosine) \(within)")
        case .nova, .subFlocks:
            let off = Self.offPlace(positions, step)
            print("FIGURE \(formation) \(off / r) R")
            #expect(off < 0.15 * r, "\(off / r) R")
            if formation == .nova { #expect(abs(step.shapeExtra.x - ShapeMusic.novaRest) < 1e-3) }
        default:
            Issue.record("\(formation) has no measure")
        }
    }

    /// A cymatics note change, its crossfade over a beat at 120 BPM, moves the held
    /// particles' mean position under 0.01 R a frame: the wipe takes them a few at a time.
    /// A soak test: 600 frames, then the 30 of the fade and 30 after.
    @Test(.soak) func aCymaticsNoteChangeMovesTheFlockSmoothly() throws {
        var fade: Float = 0
        let renderer = try FlockShapeTests.live(.cymatics) { renderer in
            renderer.steerUniforms = { u in
                let pull = u.shapeWeights.x + u.shapeWeights.y
                u.shapeKinds = SIMD4(u.shapeKinds.x, 0, u.shapeKinds.x, 5)
                u.shapeWeights.x = pull * (1 - fade)
                u.shapeWeights.y = pull * fade
            }
        }
        let step = try #require(renderer.lastStep)
        let r = step.shapeWeights.z
        func mean() throws -> SIMD3<Float> {
            let held = FlockShapeTests.held(try renderer.readPositions(), step)
            let sum = held.reduce(SIMD3<Float>.zero) { $0 + SIMD3($1.x, $1.y, $1.z) }
            return sum / Float(held.count)
        }
        var last = try mean()
        var largest: Float = 0
        for frame in 1...60 {
            fade = min(Float(frame) / 30, 1)
            try autoreleasepool {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            let now = try mean()
            largest = max(largest, simd_length(now - last))
            last = now
        }
        print("CROSSFADE cymatics \(largest / r) R a frame at most")
        #expect(largest < 0.01 * r, "\(largest / r) R a frame")
    }

    /// Rain falls and a fountain rises and falls, their streams at the speed asked, and the
    /// re-entry keeps the flock in the sphere after 1200 frames. A soak test.
    @Test(.soak, arguments: [Float(0), 1])
    func theStreamsFlowAndReEnter(_ variant: Float) throws {
        let renderer = try FlockShapeTests.live(.fountain, frames: 1200) { renderer in
            // The old fountain's streams, kept while the Fountain Jet lever (ADR 0283) exists.
            renderer.tuning[.fountainJet] = 0
            renderer.steerUniforms = { u in u.shapeKinds.y = variant }
        }
        var step = try #require(renderer.lastStep)
        step.shapeKinds.y = variant
        let r = step.shapeWeights.z
        let positions = FlockShapeTests.held(try renderer.readPositions(), step)
        let velocities = FlockShapeTests.held(try renderer.readVelocities(), step)
        var (along, speed, rising, streams, inside) = (Float(0), Float(0), 0, 0, 0)
        for (id, (position, velocity)) in zip(positions, velocities).enumerated() {
            if simd_length(Self.local(position, step)) < 1.2 * r { inside += 1 }
            guard FlockShapeTests.numbers(UInt32(id)).x < step.shapeExtra.z else { continue }
            let axial = Self.local(velocity, step).x
            along += axial
            speed += abs(axial)
            if axial > 0 { rising += 1 }
            streams += 1
        }
        along /= Float(streams)
        speed /= Float(streams)
        let up = Float(rising) / Float(streams)
        let within = Float(inside) / Float(positions.count)
        print(
            "STREAMS \(variant) along \(along / r) speed \(speed / r) R/s up \(up) within \(within)"
        )
        if variant < 0.5 {
            #expect(along < -0.5 * step.shapeExtra.y * r, "\(along)")
        } else {
            // A fountain's streams rise from the mouth and fall back: a share of them go up,
            // and they move along the axis at a good part of the launch's 1.4 R a second.
            #expect(up > 0.25 && up < 0.75, "\(up) of the streams rising")
            #expect(speed > 0.4 * 1.4 * r, "\(speed / r) R/s")
        }
        #expect(within >= 0.95, "\(within)")
    }
}
