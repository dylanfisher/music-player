import Analysis
import Foundation
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The shape library on the GPU and in its parts (ADR 0260): each formation takes the flock to
/// its shape, a weight of 0 costs nothing, a variant crossfades without a jump.
@Suite(.serialized, .largeStack) struct FlockShapeTests {
    static let shapes: [Formation] = [
        .helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .tunnel,
    ]

    /// The shader's `hash` and `random01`.
    static func random01(_ seed: UInt32) -> Float {
        var x = seed
        x ^= x >> 16
        x &*= 0x7feb_352d
        x ^= x >> 15
        x &*= 0x846c_a68b
        x ^= x >> 16
        return Float(x) * (1.0 / 4_294_967_296.0)
    }

    /// The shader's `shapeNumbers`: the R2 pair of the index in fixed point, then two hashes.
    static func numbers(_ id: UInt32) -> SIMD4<Float> {
        let x = (2_147_483_648 &+ id &* 3_242_174_889) >> 8
        let y = (2_147_483_648 &+ id &* 2_447_445_414) >> 8
        return SIMD4(
            Float(x) / 16_777_216, Float(y) / 16_777_216, random01(id &* 7 &+ 201),
            random01(id &* 7 &+ 202))
    }

    /// The shader's `shapeEven`.
    static func even(_ u: Float, _ k: Float, _ m: Float) -> Float {
        let target = 2 * Float.pi * u
        var t = target
        for _ in 0..<4 { t -= (t + k * sin(m * t) / m - target) / (1 + k * cos(m * t)) }
        return t
    }

    /// A Swift mirror of the shader's targets: where particle `id` goes on `kind`, in the
    /// frame of the axis (x along it), with the shape's radius `r`, `params` and ring `spacing`.
    static func target(
        _ kind: ShapeKind, variant: Float, id: UInt32, local: SIMD3<Float>, r: Float,
        params p: SIMD4<Float>, spacing: Float
    ) -> SIMD3<Float> {
        let h = numbers(id)
        let tau = 2 * Float.pi
        switch kind {
        case .none: return local
        // The audio-reactive kinds' places come with their shaders.
        case .cymatics, .waveTerrain, .landscape, .attractor, .nova, .fountain, .subFlocks:
            return local
        // The mirror's planes have no places (ADR 0351).
        case .mirror, .walls, .pillars, .hoops: return local
        case .helix:
            let n = max(variant.rounded(), 1)
            let x = (2 * h.y - 1) * 1.1 * r
            let angle = tau * (h.x * n).rounded(.down) / n + p.y * tau * (x / (2.2 * r)) + p.x
            let radius = 0.32 * r + 0.04 * r * (h.z - 0.5)
            return SIMD3(x, radius * cos(angle), radius * sin(angle))
        case .torusKnot:
            let knots: [SIMD2<Float>] = [[2, 3], [3, 2], [2, 5], [3, 4], [3, 5]]
            let knot = knots[min(max(Int(variant + 0.5), 0), 4)]
            let fast = simd_length(SIMD2(0.22 * knot.y, 0.72 * knot.x))
            let slow = simd_length(SIMD2(0.22 * knot.y, 0.28 * knot.x))
            let along = even(h.x, (fast - slow) / (fast + slow), knot.y)
            let rho = 0.5 * r + 0.22 * r * cos(knot.y * along)
            let turn = knot.x * along + p.w
            return SIMD3(0.22 * r * sin(knot.y * along), rho * cos(turn), rho * sin(turn))
                + 0.04 * r * SIMD3(h.y - 0.5, h.z - 0.5, h.w - 0.5)
        case .galaxy:
            let n = max(variant.rounded(), 1)
            let s = h.y.squareRoot()
            let angle =
                tau * (h.x * n).rounded(.down) / n + p.y * tau * s + p.w
                + 0.35 * (h.w - 0.5) * (1 - 0.5 * s)
            return SIMD3(
                0.08 * r * (1 - s) * (h.z - 0.5), r * s * cos(angle), r * s * sin(angle))
        case .sphere:
            let z = 2 * h.x - 1
            let phi = tau * h.y
            let s = max(1 - z * z, 0).squareRoot()
            let lobes: Float = variant > 0.5 ? 1 + 0.15 * cos(variant * phi) * s : 1
            return r * (0.55 + 0.3 * p.z) * lobes * SIMD3(z, s * cos(phi), s * sin(phi))
        case .torus:
            let angle = tau * h.x + p.w
            let phi = even(h.y, 0.2 / 0.55, 1)
            let ring = 0.55 * r + 0.2 * r * cos(phi)
            return SIMD3(0.2 * r * sin(phi), ring * cos(angle), ring * sin(angle))
        case .mobius:
            let angle = tau * h.x + p.w
            let half = 0.2 * r
            let k = cos(0.5 * angle) / (0.55 * r)
            let rest = half - 0.5 * k * half * half - 2 * half * h.y
            let width = -2 * rest / (1 + max(1 - 2 * k * rest, 0).squareRoot())
            let ring = 0.55 * r + width * cos(0.5 * angle)
            return SIMD3(width * sin(0.5 * angle), ring * cos(angle), ring * sin(angle))
        case .tunnel:
            let across = SIMD2(local.y, local.z)
            let out = across / max(simd_length(across), 1e-4)
            let scroll = p.x / tau * spacing
            let x = spacing * ((local.x - scroll) / spacing).rounded() + scroll
            return SIMD3(x, 0.45 * r * out.x, 0.45 * r * out.y)
        }
    }

    /// The particles of `values`, in identity order, that `step`'s Shape Share holds to a
    /// shape; the rest flock free.
    static func held<T>(_ values: [T], _ step: FlockUniforms) -> ArraySlice<T> {
        values.prefix(Int((step.shapeWeights.w * Float(values.count)).rounded(.up)))
    }

    /// The mean distance of the particles the share holds from their own places on the shape `step` took them
    /// to. A tunnel's is the distance from its wall and its nearest scrolled ring.
    static func offShape(_ positions: [SIMD4<Float>], _ step: FlockUniforms) -> Float {
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let b = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        let c = simd_cross(a, b)
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))!
        let r = step.shapeWeights.z
        var sum: Float = 0
        let held = Self.held(positions, step)
        for (id, position) in held.enumerated() {
            let point = SIMD3(position.x, position.y, position.z)
            let local = SIMD3(simd_dot(point, a), simd_dot(point, b), simd_dot(point, c))
            let wanted = target(
                kind, variant: step.shapeKinds.y, id: UInt32(id), local: local, r: r,
                params: step.shapeParams, spacing: step.fold.w)
            sum += simd_length(local - wanted)
        }
        return sum / Float(max(held.count, 1))
    }

    /// The same measure for `ribbons` against the shape `step` holds.
    static func ribbonsOff(_ step: FlockUniforms) throws -> Float {
        let ribbons = try Self.live(.ribbons)
        return offShape(try ribbons.readPositions(), step)
    }

    /// Each shape takes the particles its Shape Share holds near their own places, stepped as
    /// the app steps it, a command buffer a frame with the occupancy fed back, and holds them
    /// there at full pull, within the spec's 0.15 R. The held particles give up their
    /// separation, which would hold each cell near the flock's settling density, more than a
    /// thin curve holds; the free share keeps the occupancy up (ADR 0260). A soak test: seven
    /// formations of 600 frames, each waiting for the GPU, take 3.6 s on a quiet machine.
    @Test(.soak, arguments: shapes)
    func eachShapeTakesTheFlockToItsPlace(_ formation: Formation) throws {
        let renderer = try Self.live(formation)
        let step = try #require(renderer.lastStep)
        #expect(ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5)) == formation.shapeKind)
        #expect(step.shapeWeights.x == Float(Tune.formationPull.defaultValue))
        #expect(step.shapeWeights.y == 0)
        let off = Self.offShape(try renderer.readPositions(), step)
        let ribbons = try Self.ribbonsOff(step)
        let radius = step.shapeWeights.z
        print(
            "OFFS \(formation) \(off / radius) occ \(renderer.occupancy!) ribbons \(ribbons / radius)"
        )
        #expect(off < 0.15 * radius, "\(formation): \(off / radius) R")
        #expect(off < 0.5 * ribbons, "\(formation): \(off) against ribbons \(ribbons)")
    }

    /// A renderer with the director off and `formation` fixed in the panel, stepped `frames`
    /// frames with no audio as the app steps it: a command buffer a frame, so the occupancy
    /// count comes back and feeds the next frames. The organic treatment is off unless
    /// `organic`: these tests measure the places it loosens on purpose (ADR 0276).
    static func live(
        _ formation: Formation, frames: Int = 600, particles: Int = FlockLookTests.particles,
        organic: Bool = false, configure: (FlockRenderer) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.restingShapes.organic.isOn = organic
        made.restingShapes.organic.showsAwaiting = organic
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        configure(made)
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        #expect(made.occupancy != nil, "the occupancy never came back")
        return made
    }

    /// The tunnel's particles sit on its rings, which scroll with the phase, and drift with
    /// them toward the camera, from either side of the axis.
    @Test(arguments: [Float(0.6), -0.6])
    func theTunnelsRingsComeTowardTheCamera(_ elevation: Float) throws {
        let made = try Self.live(.tunnel) {
            $0.tuning[.cameraOrbit] = 0
            $0.cameraElevation = elevation
        }
        let step = try #require(made.lastStep)
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let spacing = step.fold.w
        let scroll = step.shapeParams.x / (2 * .pi) * spacing
        let positions = Self.held(try made.readPositions(), step)
        func offRings(_ shift: Float) -> Float {
            var sum: Float = 0
            for p in positions {
                let x = simd_dot(SIMD3(p.x, p.y, p.z), a) - scroll - shift
                sum += abs(x - spacing * (x / spacing).rounded())
            }
            return sum / Float(positions.count)
        }
        // On the scrolled rings, not on rings half a spacing off (a spread flock sits a
        // quarter spacing from either).
        #expect(
            offRings(0) < 0.75 * offRings(spacing / 2), "\(offRings(0)) \(offRings(spacing / 2))")
        let side: Float = made.cameraAlong > 0 ? 1 : -1
        #expect(abs(made.cameraAlong) > 0.5, "\(made.cameraAlong)")
        #expect(made.restingShapes.phaseRate * side > 0.9 * 2 * .pi * ShapeDrive.tunnelRate)
        var along: Float = 0
        let velocities = Self.held(try made.readVelocities(), step)
        for v in velocities { along += simd_dot(SIMD3(v.x, v.y, v.z), a) }
        along /= Float(velocities.count)
        // The rings move 0.3 spacings a second; the particles follow at least a third of that.
        #expect(along * side > 0.1 * spacing, "\(along) toward a camera on side \(side)")
    }

    /// Steps a ribbons renderer `frames` frames; with `forced` the shape's kinds are set to a
    /// real shape at weight 0.
    static func ribbons(forced: Bool, frames: Int = 120) throws -> [SIMD4<Float>] {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockLookTests.particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        let commands = try #require(made.makeCommandBuffer())
        for _ in 0..<frames {
            var uniforms = made.makeUniforms(
                .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            #expect(uniforms.shapeWeights.x == 0 && uniforms.shapeWeights.y == 0)
            if forced {
                uniforms.shapeKinds = SIMD4(2, 3, 3, 1)
                uniforms.shapeParams = SIMD4(1, 2, 0.5, 3)
            }
            made.encodeStep(&uniforms, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return try made.readPositions()
    }

    /// A shape at weight 0 is the old picture: the same positions to the bit.
    @Test func aShapeAtWeightZeroChangesNothing() throws {
        let plain = try Self.ribbons(forced: false)
        let again = try Self.ribbons(forced: false)
        let forced = try Self.ribbons(forced: true)
        #expect(plain == again, "two runs of the same steps differ, so none can be compared")
        #expect(plain == forced)
    }

    /// Steps a ribbons renderer 60 frames, the last with a helix at `weight`, and returns the
    /// light of the particles the Shape Share holds.
    static func heldLight(weight: Float) throws -> [Float] {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockLookTests.particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        let commands = try #require(made.makeCommandBuffer())
        var last: FlockUniforms?
        for frame in 0..<60 {
            var uniforms = made.makeUniforms(
                .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            if frame == 59 {
                var mix = ShapeMix(.helix)
                mix.first.weight = weight
                uniforms.shapeKinds = mix.kinds
                uniforms.shapeWeights.x = weight * Float(Tune.formationPull.defaultValue)
                uniforms.shapeLook = FlockRenderer.shapeLook(
                    mix, share: uniforms.shapeWeights.w, nova: uniforms.shapeExtra.x)
            }
            made.encodeStep(&uniforms, on: commands)
            last = uniforms
        }
        commands.commit()
        commands.waitUntilCompleted()
        let step = try #require(last)
        return held(try made.readLights(), step).map { max($0.x, $0.y, $0.z) }
    }

    /// A shape's light and shading come in with its weight: on a fade's first frame, at a
    /// weight of 0.001, the particles it holds are lit within 1% of how they were at 0, not
    /// at once by the shape's crowding and shading.
    @Test func aShapesLightComesInWithItsWeight() throws {
        let none = try Self.heldLight(weight: 0)
        let first = try Self.heldLight(weight: 0.001)
        let change = zip(none, first).map { abs($1 - $0) }.reduce(0, +)
        let total = none.reduce(0, +)
        #expect(total > 0)
        #expect(change < 0.01 * total, "the held light changed by \(change / total)")
    }

    /// Steps a torus knot 420 frames through `ShapeDrive`, a phrase's downbeat at frame 300,
    /// and returns the most the particles' mean speed changes in a frame after frame 240.
    /// `instant` swaps the variant at once instead.
    static func retied(instant: Bool) throws -> Float {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockLookTests.particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
        var drive = ShapeDrive(seed: 3)
        var last: Float?
        var most: Float = 0
        var swapped: Float?
        for frame in 0..<420 {
            var uniforms = made.makeUniforms(
                .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            let pull = uniforms.shapeWeights.x
            let radius = uniforms.shapeWeights.z
            let driven = drive.advance(
                ShapeDrive.Moment(
                    dt: 1.0 / 60, phraseDownbeat: frame == 300, formation: .torusKnot),
                look: ShapeMix(.torusKnot))
            var mix = driven.mix
            if instant {
                // The variant the crossfade would end on, from its first frame.
                if swapped == nil && mix.second.weight > 0 { swapped = mix.second.variant }
                if let swapped { mix = ShapeMix(.torusKnot, variant: swapped) }
            }
            uniforms.shapeKinds = mix.kinds
            uniforms.shapeWeights = SIMD4(
                mix.weights.x * pull, mix.weights.y * pull, radius, uniforms.shapeWeights.w)
            uniforms.shapeParams = driven.params
            let read = try autoreleasepool { () throws -> ArraySlice<SIMD4<Float>>? in
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(&uniforms, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                return frame >= 240 ? Self.held(try made.readVelocities(), uniforms) : nil
            }
            guard let velocities = read else { continue }
            var speed: Float = 0
            for v in velocities { speed += simd_length(SIMD3(v.x, v.y, v.z)) }
            speed /= Float(velocities.count)
            if let last { most = max(most, abs(speed - last)) }
            last = speed
        }
        #expect(drive.variant(of: .torusKnot) != nil && !drive.isRetying)
        return most
    }

    /// A torus knot's variant crossfades through `ShapeDrive` without jerking the flock: the
    /// particles' mean speed changes in a frame by under half what a swap at once makes. (The
    /// flock's center, which the spec named, barely moves either way on a shape this
    /// symmetric, so it can't tell the two apart.)
    ///
    /// The two runs go at once: reading back and adding up the velocities each frame on the
    /// CPU is most of their time.
    @Test func aVariantCrossfadeDoesNotJumpTheFlock() async throws {
        async let fading = Self.retied(instant: false)
        async let swapping = Self.retied(instant: true)
        let (faded, swapped) = try await (fading, swapping)
        #expect(faded < 0.5 * swapped, "\(faded) against \(swapped)")
    }

    /// Switching the director on or off hands the shapes' drive across: the phase and spin go
    /// on, and the torus knot keeps the variant it had.
    @Test func switchingTheDirectorHandsTheShapesOn() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
        var last: FlockUniforms?
        var knot: Float?
        for frame in 0..<900 {
            // On for 5 s, off for 5 s, on again.
            let on = (frame / 300) % 2 == 0
            made.tuning[.director] = on ? 1 : 0
            let now = made.makeUniforms(
                .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            let drive = on ? made.director.shapes : made.restingShapes
            if frame % 300 == 0, frame > 0 { #expect(drive.variant(of: .torusKnot) == knot) }
            knot = drive.variant(of: .torusKnot)
            if let last {
                let step = abs(now.shapeParams - last.shapeParams)
                #expect(step.x < 0.05 && step.w < 0.05, "frame \(frame): \(step)")
            }
            last = now
        }
        #expect(knot != nil)
    }
}
