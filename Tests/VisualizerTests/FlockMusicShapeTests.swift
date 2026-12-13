import Foundation
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The audio-reactive shapes on the GPU (ADR 0260, wave 2): each takes the particles its Shape
/// Share holds to its figure or along its flow from noise, and a change of cymatics' mode or
/// of the attractor's type moves the flock without a jump.
@Suite(.serialized, .largeStack) struct FlockMusicShapeTests {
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
        // Where the organic treatment stands a terrain (ADR 0287).
        let stand = r * SIMD3(u.organicF.x, u.organicF.y, u.organicF.z)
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
            return bent(at, terrain(at, u), u) + stand
        case .landscape:
            let (at, index) = ring(SIMD2(h.x, h.y), r, rings: 16)
            return bent(at, r * (-0.25 + 0.6 * bands(u)[index]), u) + stand
        case .nova:
            let z = 2 * h.x - 1
            let phi = tau * h.y
            let s = max(1 - z * z, 0).squareRoot()
            let (rest, full) = ShapeKind.novaRadii
            return r * (rest + (full - rest) * u.shapeExtra.x) * (0.9 + 0.2 * h.z)
                * SIMD3(z, s * cos(phi), s * sin(phi))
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
        let a = r * (0.06 + 0.22 * u.shapeExtra.w) * u.terrainWave.x
        let k = 2 * Float.pi / (0.8 * r) * u.terrainWave.y
        return a
            * (sin(k * at.x - u.shapeParams.x) + 0.6 * sin(0.7 * k * at.y + 1.3 * u.shapeParams.x))
    }

    /// The shader's `terrainSinc`, `terrainSag` and `terrainWays`.
    static func sinc(_ x: Float) -> Float { abs(x) < 1e-4 ? 1 : sin(x) / x }
    static func sag(_ theta: Float, _ w: Float) -> Float {
        theta < 1e-3 ? w * theta / 12 : 2 * w / theta * (1 - sinc(0.5 * theta))
    }
    static func ways(_ u: FlockUniforms) -> (SIMD2<Float>, SIMD2<Float>) {
        let e1 = SIMD2(cos(u.terrainBend.y), sin(u.terrainBend.y))
        return (e1, SIMD2(-e1.y, e1.x))
    }

    /// A Swift mirror of the shader's `terrainBent` (ADR 0289): the terrain's place at `at`
    /// across the axis and `height` along it, on the plate `u` bends, in the plate's frame.
    static func bent(_ at: SIMD2<Float>, _ height: Float, _ u: FlockUniforms) -> SIMD3<Float> {
        let b = u.terrainBend
        guard b.x != 0 || b.w != 0 else { return SIMD3(height, at.x, at.y) }
        let w = u.shapeWeights.z
        let (e1, e2) = ways(u)
        let (pu, pv) = (simd_dot(at, e1), simd_dot(at, e2))
        let k = b.x / (2 * w)
        let h = height + 0.5 * b.z * k * pv * pv
        let a = k * pu
        let along = pu * sinc(a) - h * sin(a)
        let up = pu * sin(0.5 * a) * sinc(0.5 * a) + h * cos(a) - sag(b.x, w)
        let t = b.w * pv / (2 * w)
        let x = cos(t) * along - sin(t) * up
        let across = x * e1 + pv * e2
        return SIMD3(sin(t) * along + cos(t) * up, across.x, across.y)
    }

    /// A Swift mirror of the shader's `terrainUnbent`'s point: `q`, in the plate's frame,
    /// unbent, as its height from the bent sheet and its place across the axis on the flat
    /// plate.
    static func unbent(_ q: SIMD3<Float>, _ u: FlockUniforms) -> SIMD3<Float> {
        let b = u.terrainBend
        guard b.x != 0 || b.w != 0 else { return q }
        let w = u.shapeWeights.z
        let (e1, e2) = ways(u)
        let yz = SIMD2(q.y, q.z)
        let pv = simd_dot(yz, e2)
        let t = b.w * pv / (2 * w)
        let qu = simd_dot(yz, e1)
        let pu = cos(t) * qu + sin(t) * q.x
        let pn = -sin(t) * qu + cos(t) * q.x + sag(b.x, w)
        let k = b.x / (2 * w)
        var (height, along): (Float, Float)
        if k < 1e-3 {
            (height, along) = (pn - 0.5 * k * pu * pu, pu)
        } else {
            let rho = 1 / k
            (height, along) = (rho - simd_length(SIMD2(pu, rho - pn)), rho * atan2(pu, rho - pn))
        }
        height -= 0.5 * b.z * k * pv * pv
        let across = along * e1 + pv * e2
        return SIMD3(height, across.x, across.y)
    }

    /// The shader's attractor field at `local`, in the frame of the axis, as a unit way, for
    /// the showing's flow in `form` (`FlockUniforms.shapeForm`, ADR 0303).
    static func flow(
        _ variant: Float, _ local: SIMD3<Float>, r: Float, form: SIMD4<Float> = .zero
    ) -> SIMD3<Float> {
        let (rho, sigma) = (28 + form.z, 10 + form.w)
        let frame: SIMD4<Float> =
            variant < 0.5 ? [rho, 0, 0, rho - 3] : [1.6, 0, 0, 0.7]
        let q = SIMD3(local.y, local.z, local.x) * (frame.x / r) + SIMD3(frame.y, frame.z, frame.w)
        let f: SIMD3<Float>
        if variant < 0.5 {
            f = SIMD3(sigma * (q.y - q.x), q.x * (rho - q.z) - q.y, q.x * q.y - 8 / 3 * q.z)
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
        let stand = r * SIMD3(step.organicF.x, step.organicF.y, step.organicF.z)
        for position in held {
            let at = unbent(local(position, step) - stand, step)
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

    /// The jets (ADR 0283) of the longest draw, which reach past the flock's bound, framed as a
    /// field form is (ADR 0287): seen from outside, at the oblique view, from 4 s, as they grow,
    /// to 10 s in, the core stays in the frame's middle three quarters and most of the flock in
    /// the frame, which the jets may leave; by 10 s a tenth of the flock is out along the axis
    /// past 1.2 shape radii from where the form stands.
    @Test func theFountainJetIsFramedAsAFieldForm() throws {
        let seed = try FountainStills.seed(FountainStills.styles[0].1)
        let made = try FlockShapeTests.live(
            .fountain, frames: 240, particles: 16_384, organic: true
        ) {
            $0.follow(track: OrganicStills.track("hard"), seed: seed)
            $0.restingShapes.organic.heldView = .oblique
        }
        var (whole, core, out) = (Float(1), Float(0), Float(0))
        for _ in 0..<7 {
            let step = try #require(made.lastStep)
            #expect(step.shapeKinds.y == 1)
            let positions = try made.readPositions()
            whole = min(whole, Self.inFrame(positions, step))
            let r = step.shapeWeights.z
            let stand = r * SIMD3(step.organicF.x, step.organicF.y, step.organicF.z)
            let (a, b, c) = ShapeLegibilityTests.frame(step)
            let at = stand + r * SIMD3<Float>(0, 0.3, 0.1)
            let clip = step.viewProjection * SIMD4(at.x * a + at.y * b + at.z * c, 1)
            core = max(core, clip.w > 1e-4 ? max(abs(clip.x), abs(clip.y)) / clip.w : .infinity)
            out =
                Float(positions.filter { abs(Self.local($0, step).x - stand.x) > 1.2 * r }.count)
                / Float(positions.count)
            try OrganicShapeTests.step(made, frames: 60)
        }
        print("JET FRAMED in frame \(whole) core at \(core) of the half frame out \(out)")
        #expect(out >= 0.1, "\(out) of the flock out along the axis")
        #expect(core <= 0.75, "the core at \(core) of the half frame")
        #expect(whole >= 0.5, "\(whole) of the flock in frame")
    }

    /// The jet and the wave terrain take a field form's frame (ADR 0287) through every stage
    /// that could override it: after the camera floor, the camera stands at the oblique view's
    /// 1.5 of the grown form's radii, the jets' framing no longer pulling it back; the form
    /// stands off the center; the flock's steering eases to the panel's by the whole
    /// prominence; and the treatment lights the particles, against a twin whose last step has
    /// none: the terrain's places keep their light (measured 1.7 of the twin's; 0.31 with their
    /// cover left out, dimmed as the free flock), its free flock gains less than a fog's (1.5;
    /// 2.04 lit by its whole nearness to the disc), and the jet's free flock gains (2.0; 1.2
    /// with the jet's own dark kept under the treatment's dimming). 0.9 s.
    @Test(arguments: [Formation.fountain, .waveTerrain])
    func aFramedShapeReachesTheRenderer(_ formation: Formation) throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(formation, frames: 480, particles: 4_096, organic: true) {
                $0.restingShapes.organic.heldView = .oblique
                // The jet's body's entrainment (ADR 0290) gathers the free flock away from the
                // jet's light, which lowers the gain measured here; it has its own wiring test,
                // so this one measures the treatment on the jet without it.
                if formation == .fountain { $0.tuning[.jetEntrainment] = 0 }
            }
        }
        made[1].steerUniforms = { $0.organicA.x = 0 }
        for renderer in made { try OrganicShapeTests.step(renderer, frames: 1) }
        let step = try #require(made[0].lastStep)
        let r = step.shapeWeights.z
        let camera = step.view.z + FlockRenderer.sphereRadius
        let stand = simd_length(SIMD3(step.organicF.x, step.organicF.y, step.organicF.z))
        let held = Int(step.shapeWeights.w * Float(made[0].particleCount))
        func mean(_ lights: [SIMD4<Float>], _ range: Range<Int>) -> Float {
            range.reduce(0) { $0 + lights[$1].x + lights[$1].y + lights[$1].z } / Float(range.count)
        }
        let (on, off) = (try made[0].readLights(), try made[1].readLights())
        let free = held..<on.count
        let heldGain = mean(on, 0..<held) / mean(off, 0..<held)
        let freeGain = mean(on, free) / mean(off, free)
        print(
            "FRAMED \(formation) camera \(camera) form radius \(r) stand \(stand) light on "
                + "held \(heldGain) free \(freeGain) steering \(step.organicD.w) of "
                + "\(step.organicA.x)")
        #expect(r >= 1.14 * ShapeKind.radiusShare * FlockRenderer.sphereRadius)
        #expect(abs(camera - 1.5 * r) <= 0.1 * r, "camera \(camera), form radius \(r)")
        #expect(stand >= 0.24, "stands \(stand) radii off")
        #expect(step.organicA.x > 0 && abs(step.organicD.w - step.organicA.x) <= 1e-4)
        if formation == .fountain {
            #expect(freeGain > 1.5, "the free flock's light \(freeGain) of the twin's")
        } else {
            #expect(heldGain > 0.8, "the places' light \(heldGain) of the twin's")
            #expect(freeGain < 1.75, "the free flock's light \(freeGain) of the twin's")
        }
    }

    /// The jet's body (ADR 0290) reaches the steer kernel through every stage that could
    /// override its levers: with the director on, the steer pass's entrainment is the Jet
    /// Entrainment lever times the showing's draw (a product on the CPU, within 1e-6), and with
    /// it and the other three levers at 0 the body's uniforms are 0, so the kernel runs ADR
    /// 0283's flow, whose particles match ADR 0287's bit for bit (the ADR records the
    /// digests). The entrainment moves the free flock: 2 s in, its mean distance from where it
    /// is without the entrainment is far past a GPU's rounding (1e-6, `OrganicShapeTests`).
    @Test func theJetsEntrainmentReachesTheKernel() throws {
        let made = try [0, 0.37, 1].map { lever in
            try FlockShapeTests.live(.fountain, frames: 120, particles: 4_096, organic: true) {
                $0.tuning[.director] = 1
                $0.follow(track: OrganicStills.track("hard"), seed: 7)
                for tune in [Tune.jetGirth, .jetKink, .jetBillows] { $0.tuning[tune] = 0 }
                $0.tuning[.jetEntrainment] = lever
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        #expect(steps[2].shapeKinds.x == Float(ShapeKind.fountain.rawValue))
        #expect(steps[2].fountainBody.x > 0)
        #expect(abs(steps[1].fountainBody.x - 0.37 * steps[2].fountainBody.x) <= 1e-6)
        #expect(steps[0].fountainBody == .zero)
        #expect(steps[0].fountainBend.x == 0 && steps[0].fountainBend.y == 0)
        let held = Int(steps[0].shapeWeights.w * Float(made[0].particleCount))
        let (still, entrained) = (try made[0].readPositions(), try made[2].readPositions())
        let free = held..<still.count
        let moved =
            free.reduce(Float(0)) { sum, index in
                let (a, b) = (still[index], entrained[index])
                return sum + simd_length(SIMD3(a.x - b.x, a.y - b.y, a.z - b.z))
            } / Float(free.count)
        print("JET ENTRAINED the free flock moved \(moved) on average")
        #expect(moved > 1e-3, "the free flock moved \(moved)")
        #expect(entrained.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// A terrain showing's bend (ADR 0289) reaches the steer kernel through every stage that
    /// could override it: the treatment's frame and its fade in, the panel's levers (the saddle
    /// at half) and the uniforms. Pinned at a curl past a half-pipe, twisted, with the director
    /// off and the treatment on, both terrains' held particles sit on the bent places the
    /// Swift mirror gives (measured 0.02 of a radius off for each), and they are off the flat
    /// plate's places by what the mirror's bent places are, on average (0.22 radii for the
    /// wave terrain, 0.24 for the landscape; at 0 the flat places would hold them).
    /// The uniforms are the bend shown times the levers, to a GPU float's tolerance of 1e-4.
    /// The rings' unevenness is off, which the mirror leaves out. 1 s.
    @Test(arguments: [Formation.waveTerrain, .landscape])
    func aTerrainsBendReachesTheKernel(_ formation: Formation) throws {
        var pin = TerrainBend.Draw.flat
        (pin.bend, pin.way, pin.saddle, pin.twist) = (1.2 * .pi, 0.7, 0.8, 0.3 * .pi)
        let made = try FlockShapeTests.live(
            formation, frames: 600, particles: 16_384, organic: true
        ) {
            $0.restingShapes.organic.terrain.pinned = pin
            $0.tuning[.formAndField] = 0
            $0.tuning[.terrainSaddle] = 0.5
        }
        let step = try #require(made.lastStep)
        let shown = made.restingShapes.organic.terrain.bend * SIMD4(1, 1, 0.5, 1)
        #expect(simd_reduce_max(simd_abs(step.terrainBend - shown)) <= 1e-4)
        #expect(step.terrainBend.x >= 0.95 * pin.bend, "the bend \(step.terrainBend.x)")
        let r = step.shapeWeights.z
        let kind = formation.shapeKind
        var flat = step
        flat.terrainBend = .zero
        let positions = try made.readPositions()
        var (onBent, offFlat, apart, count) = (Float(0), Float(0), Float(0), 0)
        for (id, position) in FlockShapeTests.held(positions, step).enumerated() {
            guard let bent = Self.place(kind, variant: 0, id: UInt32(id), step: step),
                let even = Self.place(kind, variant: 0, id: UInt32(id), step: flat)
            else { continue }
            let at = Self.local(position, step)
            onBent += simd_distance(at, bent)
            offFlat += simd_distance(at, even)
            apart += simd_distance(bent, even)
            count += 1
        }
        let scale = 1 / (r * Float(max(count, 1)))
        (onBent, offFlat, apart) = (onBent * scale, offFlat * scale, apart * scale)
        print("TERRAIN BEND \(formation) on bent \(onBent) off flat \(offFlat) apart \(apart)")
        #expect(onBent <= 0.1, "\(onBent) radii off the bent places")
        #expect(offFlat >= 0.15, "\(offFlat) radii off the flat places")
        #expect(abs(offFlat - apart) <= 0.1, "\(offFlat) radii off the flat, \(apart) expected")
    }

    /// A terrain showing's pulls (ADR 0293) reach the steer kernel through the treatment's
    /// frame, the Terrain Pulls lever and the uniforms: pinned at full pulls with the director
    /// off, the uniform is the lever times the pulls shown (a product on the CPU, within
    /// 1e-6), and the held particles stand off their ring places by far past a GPU's rounding
    /// at the lever's 1, not at its 0. Fails if the uniform drops the lever or the kernel
    /// ignores it. 0.5 s.
    @Test func aTerrainsPullsReachTheKernel() throws {
        var pin = TerrainBend.Draw.flat
        pin.pulls = 1
        let made = try [0, 0.37, 1].map { lever in
            try FlockShapeTests.live(.waveTerrain, frames: 120, particles: 4_096, organic: true) {
                $0.restingShapes.organic.terrain.pinned = pin
                $0.tuning[.terrainPulls] = lever
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        let shown = made[2].restingShapes.organic.terrain.waves.z
        #expect(shown > 0.5, "the pulls shown \(shown)")
        #expect(abs(steps[2].terrainWave.z - shown) <= 1e-6)
        #expect(abs(steps[1].terrainWave.z - 0.37 * shown) <= 1e-6)
        #expect(steps[0].terrainWave == TerrainBend.restWaves)
        let r = steps[2].shapeWeights.z
        let (rings, pulled) = (
            FlockShapeTests.held(try made[0].readPositions(), steps[0]),
            FlockShapeTests.held(try made[2].readPositions(), steps[2])
        )
        let moved =
            zip(rings, pulled).reduce(Float(0)) { sum, pair in
                let (a, b) = pair
                return sum + simd_length(SIMD3(a.x - b.x, a.y - b.y, a.z - b.z))
            } / (r * Float(max(rings.count, 1)))
        print("TERRAIN PULLS the held particles moved \(moved) radii")
        #expect(moved > 0.02, "the held particles moved \(moved) radii")
    }

    /// An attractor showing's flow (ADR 0303) reaches the steer kernel through `ShapeMusic`'s
    /// frame, the Shape Proportions lever and the uniforms: pinned at a wide, fast flow with the
    /// director off, the uniform's ρ and σ are the lever times the offsets shown (a product on
    /// the CPU, within 1e-6), 0 at the lever's 0, and the flock moves elsewhere at the lever's
    /// 1 than at its 0. Fails if the uniform drops the lever or the field ignores it.
    @Test func anAttractorsFlowReachesTheKernel() throws {
        let made = try [0, 0.37, 1].map { lever in
            try FlockShapeTests.live(.attractor, frames: 120, particles: 4_096) {
                $0.restingShapes.music.lorenz.pinned = .init(sigma: 13, rho: 38)
                $0.tuning[.shapeProportions] = lever
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        let shown = made[2].restingShapes.music.lorenz.offsets
        #expect(shown.x > 3 && shown.y > 1, "the offsets shown \(shown)")
        for (step, lever) in zip(steps, [Float(0), 0.37, 1]) {
            #expect(abs(step.shapeForm.z - lever * shown.x) <= 1e-6, "\(lever)")
            #expect(abs(step.shapeForm.w - lever * shown.y) <= 1e-6, "\(lever)")
        }
        let apart = OrganicShapeTests.farthest(
            try made[0].readPositions(), try made[2].readPositions())
        print("ATTRACTOR FLOW farthest apart \(apart)")
        #expect(apart > 1e-3, "the flock moved \(apart)")
    }

    /// A terrain showing pinned flat, with today's waves, draws bit for bit as one whose
    /// levers are all at 0 (ADR 0289): the bend's whole path, eased, through the treatment's
    /// frame and the levers, leaves the old picture exactly (and, by digest, the picture
    /// before the bend was built). 0.4 s.
    @Test func aFlatTerrainShowingIsTheOldPicture() throws {
        let made = try [true, false].map { pinned in
            try FlockShapeTests.live(.waveTerrain, frames: 120, particles: 4_096, organic: true) {
                if pinned {
                    $0.restingShapes.organic.terrain.pinned = .flat
                } else {
                    for tune in [
                        Tune.terrainBend, .terrainSaddle, .terrainTwist, .terrainWaves,
                        .terrainPulls,
                    ] {
                        $0.tuning[tune] = 0
                    }
                }
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        #expect(steps[0].terrainBend == .zero && steps[0].terrainWave == TerrainBend.restWaves)
        #expect(try made[0].readPositions() == made[1].readPositions())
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
                cosine += simd_dot(
                    simd_normalize(v), Self.flow(step.shapeKinds.y, at, r: r, form: step.shapeForm))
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
    /// A soak test: 600 frames, then the 30 of the fade and 30 after, on the plate's places
    /// and on the standing wave's field (ADR 0332), where the wipe hands each particle from one
    /// note's surfaces to the other's.
    @Test(.soak, arguments: [false, true])
    func aCymaticsNoteChangeMovesTheFlockSmoothly(_ organic: Bool) throws {
        var fade: Float = 0
        let renderer = try FlockShapeTests.live(.cymatics, organic: organic) { renderer in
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

    /// Rain fading in over a second, its weight eased from 0 as `ShapeDrive` eases a change of
    /// look, after 1 s of the flock at none of it, at 16,384 particles: its streams start to re-enter at the top a
    /// few drops at a time, each particle from its own weight (rule 4), not every held particle
    /// below the bottom in the frame the weight passes 0.5. A re-entry is a rise along the axis
    /// of over a shape radius in one frame; across the fade in and a second after it, no frame
    /// has more than 1% of the flock re-enter (measured: 3.3% in one frame before, 0.2% after).
    @Test func rainsReEntryStartsAFewDropsAtATime() throws {
        var fade: Float = 0
        let particles = 16_384
        let renderer = try FlockShapeTests.live(.fountain, frames: 60, particles: particles) {
            renderer in
            renderer.steerUniforms = { u in
                u.shapeKinds.y = 0
                u.shapeWeights.x *= fade
                u.shapeWeights.y *= fade
                u.shapeLook.x *= fade
                u.shapeLook.w *= fade
            }
        }
        var before = try renderer.readPositions()
        var (largest, at) = (0, 0)
        for frame in 1...120 {
            let t = min(Float(frame) / 60, 1)
            fade = t * t * (3 - 2 * t)
            try autoreleasepool {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            let step = try #require(renderer.lastStep)
            let r = step.shapeWeights.z
            let after = try renderer.readPositions()
            let wrapped = zip(before, after).count { was, now in
                Self.local(now, step).x - Self.local(was, step).x > r
            }
            if wrapped > largest { (largest, at) = (wrapped, frame) }
            before = after
        }
        print("REENTRY at most \(largest) in frame \(at)")
        #expect(largest <= particles / 100, "\(largest) in frame \(at)")
    }

    /// The largest drop of a held particle's speed in one frame, over the top speed, while
    /// `formation`, held 3 s at 8,192 particles, fades out over a second and is gone for a
    /// second: its weight eased from whole as `ShapeDrive` eases a change of look. `configure`
    /// sets the renderer up before the first step and may scale the steering's uniforms.
    static func largestDrop(
        _ formation: Formation, soft: Bool, configure: @escaping (inout FlockUniforms) -> Void
    ) throws -> Float {
        var fade: Float = 1
        let particles = 8192
        let renderer = try FlockShapeTests.live(formation, frames: 180, particles: particles) {
            renderer in
            renderer.tuning[.softLimits] = soft ? 1 : 0
            renderer.steerUniforms = { u in
                configure(&u)
                u.shapeWeights.x *= fade
                u.shapeWeights.y *= fade
                u.shapeLook.x *= fade
                u.shapeLook.w *= fade
            }
        }
        let held = Int((try #require(renderer.lastStep).shapeWeights.w * Float(particles)))
        var before = try renderer.readVelocities()
        var largest: Float = 0
        for frame in 1...120 {
            let t = min(Float(frame) / 60, 1)
            fade = 1 - t * t * (3 - 2 * t)
            try autoreleasepool {
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            let top = try #require(renderer.lastStep).motion.y
            let after = try renderer.readVelocities()
            for (was, now) in zip(before.prefix(held), after.prefix(held)) {
                let drop =
                    simd_length(SIMD3(was.x, was.y, was.z))
                    - simd_length(SIMD3(now.x, now.y, now.z))
                largest = max(largest, drop / top)
            }
            before = after
        }
        return largest
    }

    /// A shape's streams slow as it fades out, not in the frame its weight reaches 0: the
    /// speed the shape lets them past the top follows its weight (item 7, rule 4). The jet's
    /// stream share runs at 2.2 radii a second, about three times the top; with its top held
    /// whole until the weight was 0, a held particle lost 1.93 times the top in that frame,
    /// 3.16 with Soft Speed Limits on (measured: 0.67 and 0.90 with it following the weight).
    /// Fails with the jet's `top` not multiplied by `weight` in `shapeMusicDelta`. Under 1 s.
    @Test(arguments: [false, true]) func aStreamSlowsAsItsShapeFadesOut(_ soft: Bool) throws {
        let largest = try Self.largestDrop(.fountain, soft: soft) { _ in }
        print("STREAM DROP soft \(soft): \(largest) of the top in a frame")
        #expect(largest <= (soft ? 2 : 1.2), "\(largest)")
    }

    /// Rain at full drive, its drops falling at up to three times the top: a drop not of the
    /// streams' share that fell from the cloud re-enters above it, where it takes the cloud's
    /// branch and its top fell to the flock's in one frame. Its speed comes down over a few
    /// frames, as it does with Soft Speed Limits on, not at once (item 7, rule 4): a frame
    /// takes at most 1 - e^(-16/60), 23%, of its speed, about half the top for the fastest
    /// drop. Measured while rain fades out: the clamp took 1.14 times the top from a held
    /// particle in one frame. Fails with the cloud branch's `top` taken out of
    /// `shapeMusicDelta`. Under 1 s.
    @Test(arguments: [false, true]) func aReEnteredDropSlowsOverFrames(_ soft: Bool) throws {
        let largest = try Self.largestDrop(.fountain, soft: soft) { u in
            u.shapeKinds.y = 0
            u.shapeExtra.y = ShapeMusic.rainSpeed + ShapeMusic.rainPerDrive
        }
        print("REENTERED DROP soft \(soft): \(largest) of the top in a frame")
        #expect(largest <= 0.75, "\(largest)")
    }

    /// Rain falls, its streams at the speed asked, and the re-entry keeps the flock in the
    /// sphere after 1200 frames. A soak test.
    @Test(.soak) func theStreamsFlowAndReEnter() throws {
        let renderer = try FlockShapeTests.live(.fountain, frames: 1200) { renderer in
            renderer.steerUniforms = { u in u.shapeKinds.y = 0 }
        }
        var step = try #require(renderer.lastStep)
        step.shapeKinds.y = 0
        let r = step.shapeWeights.z
        let positions = FlockShapeTests.held(try renderer.readPositions(), step)
        let velocities = FlockShapeTests.held(try renderer.readVelocities(), step)
        var (along, speed, streams, inside) = (Float(0), Float(0), 0, 0)
        for (id, (position, velocity)) in zip(positions, velocities).enumerated() {
            if simd_length(Self.local(position, step)) < 1.2 * r { inside += 1 }
            guard FlockShapeTests.numbers(UInt32(id)).x < step.shapeExtra.z else { continue }
            let axial = Self.local(velocity, step).x
            along += axial
            speed += abs(axial)
            streams += 1
        }
        along /= Float(streams)
        speed /= Float(streams)
        let within = Float(inside) / Float(positions.count)
        print("STREAMS along \(along / r) speed \(speed / r) R/s within \(within)")
        #expect(along < -0.5 * step.shapeExtra.y * r, "\(along)")
        #expect(within >= 0.95, "\(within)")
    }
}
