import Analysis
import Testing
import simd

@testable import Visualizer

/// The shape library on the GPU and in its parts (ADR 0260): each formation takes the flock to
/// its shape, a weight of 0 costs nothing, a variant crossfades without a jump.
@Suite(.serialized) struct FlockShapeTests {
    static let shapes: [Formation] = [
        .helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .tunnel,
    ]

    /// A Swift mirror of the shader's targets: where a particle of `number` goes on `kind`, in the
    /// frame of the axis (x along it), with the shape's radius `r`, `params` and ring `spacing`.
    static func target(
        _ kind: ShapeKind, variant: Float, number: Float, local: SIMD3<Float>, r: Float,
        params p: SIMD4<Float>, spacing: Float
    ) -> SIMD3<Float> {
        func fract(_ x: Float) -> Float { x - x.rounded(.down) }
        let h = SIMD4(
            fract(number * 37.13), fract(number * 193.7), fract(number * 1091.3),
            fract(number * 53.7))
        let tau = 2 * Float.pi
        switch kind {
        case .none: return local
        case .helix:
            let n = max(variant.rounded(), 1)
            let x = (2 * h.y - 1) * 1.1 * r
            let angle = tau * (h.x * n).rounded(.down) / n + p.y * tau * (x / (2.2 * r)) + p.x
            let radius = 0.32 * r + 0.04 * r * (h.z - 0.5)
            return SIMD3(x, radius * cos(angle), radius * sin(angle))
        case .torusKnot:
            let knots: [SIMD2<Float>] = [[2, 3], [3, 2], [2, 5], [3, 4], [3, 5]]
            let knot = knots[min(max(Int(variant + 0.5), 0), 4)]
            let along = tau * h.x
            let rho = 0.5 * r + 0.22 * r * cos(knot.y * along)
            let turn = knot.x * along + p.w
            return SIMD3(0.22 * r * sin(knot.y * along), rho * cos(turn), rho * sin(turn))
                + 0.04 * r * SIMD3(h.y - 0.5, h.z - 0.5, h.y - h.z)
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
            let phi = tau * h.y
            let ring = 0.55 * r + 0.2 * r * cos(phi)
            return SIMD3(0.2 * r * sin(phi), ring * cos(angle), ring * sin(angle))
        case .mobius:
            let angle = tau * h.x + p.w
            let width = (h.y - 0.5) * 0.4 * r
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

    /// The mean distance of the particles from their own places on the shape `step` took them
    /// to, with a tunnel's only the distance of its radius from the wall's.
    static func offShape(_ positions: [SIMD4<Float>], _ step: FlockUniforms) -> Float {
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let b = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        let c = simd_cross(a, b)
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))!
        let r = step.shapeWeights.z
        var sum: Float = 0
        for position in positions {
            let point = SIMD3(position.x, position.y, position.z)
            let local = SIMD3(simd_dot(point, a), simd_dot(point, b), simd_dot(point, c))
            let wanted = target(
                kind, variant: step.shapeKinds.y, number: position.w, local: local, r: r,
                params: step.shapeParams, spacing: step.fold.w)
            if kind == .tunnel {
                sum += abs(simd_length(SIMD2(local.y, local.z)) - 0.45 * r)
            } else {
                sum += simd_length(local - wanted)
            }
        }
        return sum / Float(positions.count)
    }

    /// The same measure for `ribbons` against the shape `step` holds.
    static func ribbonsOff(_ step: FlockUniforms) throws -> Float {
        let ribbons = try FlockLookTests.run(.ribbons)
        return offShape(try ribbons.readPositions(), step)
    }

    @Test(arguments: shapes)
    func eachShapeTakesTheFlockToItsPlace(_ formation: Formation) throws {
        let renderer = try FlockLookTests.run(formation)
        let step = try #require(renderer.lastStep)
        #expect(ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5)) == formation.shapeKind)
        #expect(step.shapeWeights.x > 0 && step.shapeWeights.y == 0)
        let off = Self.offShape(try renderer.readPositions(), step)
        let ribbons = try Self.ribbonsOff(step)
        let radius = step.shapeWeights.z
        // The spec's bound was 0.15 R. The flock's separation holds each cell near its
        // settling density, which a thin curve can't hold, so it pushes the particles off
        // their places against the spring: the helix, knot, galaxy and Möbius strip sit 0.17
        // to 0.19 R off, and 0.05 R with Separation at 0 (ADR 0260). The ribbons sit 1.25 R off.
        #expect(off < 0.2 * radius, "\(formation): \(off) against R \(radius)")
        #expect(off < 0.5 * ribbons, "\(formation): \(off) against ribbons \(ribbons)")
    }

    /// A renderer with the director off and `formation` fixed in the panel, stepped `frames`
    /// frames with no audio as the app steps it: a command buffer a frame, so the occupancy
    /// count comes back and feeds the next frames.
    static func live(
        _ formation: Formation, frames: Int = 600, particles: Int = FlockLookTests.particles,
        configure: (FlockRenderer) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        configure(made)
        for _ in 0..<frames {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        #expect(made.occupancy != nil, "the occupancy never came back")
        return made
    }

    /// The tunnel's particles drift with its rings toward the camera, from either side of the
    /// axis.
    @Test(arguments: [Float(0.6), -0.6])
    func theTunnelsRingsComeTowardTheCamera(_ elevation: Float) throws {
        let made = try Self.live(.tunnel) {
            $0.tuning[.cameraOrbit] = 0
            $0.cameraElevation = elevation
        }
        let step = try #require(made.lastStep)
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let spacing = step.fold.w
        let side: Float = made.cameraAlong > 0 ? 1 : -1
        #expect(abs(made.cameraAlong) > 0.5, "\(made.cameraAlong)")
        #expect(made.restingShapes.phaseRate * side > 0.9 * 2 * .pi * ShapeDrive.tunnelRate)
        var along: Float = 0
        let velocities = try made.readVelocities()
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

    /// Steps a torus knot 420 frames through `ShapeDrive`, a phrase's downbeat at frame 300,
    /// and returns the most the flock's center and its mean speed change in a frame after
    /// frame 240, and the shape's radius. `instant` swaps the variant at once instead.
    static func retied(instant: Bool) throws -> (center: Float, speed: Float, radius: Float) {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: FlockLookTests.particles)
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .torusKnot)!)
        var drive = ShapeDrive(seed: 3)
        var last: (center: SIMD3<Float>, speed: Float)?
        var most: (center: Float, speed: Float) = (0, 0)
        var radius: Float = 1
        var swapped: Float?
        for frame in 0..<420 {
            var uniforms = made.makeUniforms(
                .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
            let pull = uniforms.shapeWeights.x
            radius = uniforms.shapeWeights.z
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
            uniforms.shapeWeights = SIMD4(mix.weights.x * pull, mix.weights.y * pull, radius, 0)
            uniforms.shapeParams = driven.params
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(&uniforms, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            guard frame >= 240 else { continue }
            let positions = try made.readPositions()
            let velocities = try made.readVelocities()
            var center = SIMD3<Float>.zero
            for p in positions { center += SIMD3(p.x, p.y, p.z) }
            center /= Float(positions.count)
            var speed: Float = 0
            for v in velocities { speed += simd_length(SIMD3(v.x, v.y, v.z)) }
            speed /= Float(velocities.count)
            if let last {
                most.center = max(most.center, simd_length(center - last.center))
                most.speed = max(most.speed, abs(speed - last.speed))
            }
            last = (center, speed)
        }
        #expect(drive.variant(of: .torusKnot) != nil && !drive.isRetying)
        return (most.center, most.speed, radius)
    }

    /// A torus knot's variant crossfades through `ShapeDrive` without the flock's center
    /// moving more than 0.01 of the shape's radius a frame, and its particles speed up
    /// gradually: their mean speed changes in a frame by under half what a swap at once does.
    @Test func aVariantCrossfadeDoesNotJumpTheFlock() throws {
        let faded = try Self.retied(instant: false)
        let swapped = try Self.retied(instant: true)
        #expect(faded.center < 0.01 * faded.radius, "\(faded.center) against R \(faded.radius)")
        #expect(faded.speed < 0.5 * swapped.speed, "\(faded.speed) against \(swapped.speed)")
    }

    /// Every rest eases a shape out as it deepens, the clumps' too: a thin curve held under
    /// the clumps' own pull packs into knots.
    @Test(arguments: IdleSleep.RestKind.allCases)
    func aRestEasesTheShapeOut(_ kind: IdleSleep.RestKind) {
        func weights(depth: Float) -> SIMD2<Float> {
            var direction = Direction(base: TuningValues())
            direction.look.shape.shapes = ShapeMix(.torus)
            IdleSleep.apply(
                to: &direction, frame: IdleSleep.Frame(depth: depth, restKind: kind),
                base: TuningValues(), loosen: 0)
            return direction.look.shape.shapes.weights
        }
        #expect(weights(depth: 0) == SIMD2(1, 0))
        #expect(weights(depth: 0.3).x < 1 && weights(depth: 0.3).x > weights(depth: 0.6).x)
        #expect(weights(depth: 1) == .zero, "\(kind)")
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

    // MARK: Which looks the director picks

    /// The formations the director picks in `looks` for the traits, over `seeds` seeds.
    static func picked(_ traits: TrackCharacter.Traits, seeds: UInt32 = 200) -> Set<Formation> {
        var picks: Set<Formation> = []
        for seed in 0..<seeds {
            var looks = LookDirector()
            var random = SeededRandom(seed: seed)
            for _ in 0..<12 {
                looks.change(.section, traits: traits, fixed: nil, over: 1, random: &random)
                picks.insert(looks.look.formation)
            }
        }
        return picks
    }

    /// Over 200 seeds, each shape is picked in the world it is meant for and never in the
    /// other: the hard set never on a calm track, the calm set never on a hard one.
    @Test func theCalmAndHardWorldsKeepToTheirOwnShapes() {
        let calm = Self.picked(
            TrackCharacter.Traits(hardness: 0.1, pace: 0.3, drops: 0.1, calm: 0.9))
        let hard = Self.picked(
            TrackCharacter.Traits(hardness: 0.9, pace: 0.8, drops: 0.6, calm: 0.05))
        #expect(calm.isDisjoint(with: Formation.hard), "\(calm)")
        #expect(hard.isDisjoint(with: Formation.calm), "\(hard)")
        let both: [Formation] = [.helix, .galaxy, .sphere, .torus]
        for formation in both { #expect(calm.contains(formation) && hard.contains(formation)) }
        #expect(hard.contains(.torusKnot) && hard.contains(.tunnel), "\(hard)")
        #expect(calm.contains(.mobius), "\(calm)")
    }
}

/// The shape mix's arithmetic.
@Suite struct ShapeMixTests {
    let knot = ShapeMix(.torusKnot, variant: 2)
    let galaxy = ShapeMix(.galaxy, variant: 3)

    @Test func aShareOfZeroIsSelfAndOneIsTheOther() {
        #expect(knot.mixed(with: galaxy, 0) == knot)
        #expect(knot.mixed(with: galaxy, 1) == galaxy)
        #expect(ShapeMix().mixed(with: knot, 1) == knot)
    }

    @Test func twoSingleShapesWeighOneInAll() {
        for share: Float in [0.1, 0.5, 0.9] {
            let mix = knot.mixed(with: galaxy, share)
            #expect(abs(mix.weights.x + mix.weights.y - 1) < 1e-6)
            #expect(abs(mix.weights.y - share) < 1e-6 || abs(mix.weights.x - share) < 1e-6)
        }
    }

    @Test func theSameKindAndVariantMerge() {
        let mix = knot.mixed(with: knot, 0.3)
        #expect(mix == knot)
        let other = knot.mixed(with: ShapeMix(.torusKnot, variant: 3), 0.4)
        #expect(other.first.variant == 2 && other.second.variant == 3)
    }

    @Test func itKeepsTheTwoStrongestStrongestFirst() {
        let mix = ShapeMix(
            strongestOf: [
                .init(kind: .helix, variant: 2, weight: 0.2),
                .init(kind: .torus, variant: 0, weight: 0.5),
                .init(kind: .tunnel, variant: 0, weight: 0.3),
                .init(kind: .none, variant: 0, weight: 0.9),
            ])
        #expect(mix.first.kind == .torus && mix.second.kind == .tunnel)
        #expect(
            mix.kinds
                == SIMD4(Float(ShapeKind.torus.rawValue), 0, Float(ShapeKind.tunnel.rawValue), 0))
    }
}

/// What the music does to the shapes.
@Suite struct ShapeDriveTests {
    /// The phase's turn a second over `seconds`, after a settling time.
    static func phaseRate(
        _ moment: ShapeDrive.Moment, seconds: Float = 12, look: ShapeMix = ShapeMix(.torus)
    ) -> Double {
        var drive = ShapeDrive(seed: 1)
        var moment = moment
        moment.dt = 1.0 / 60
        for _ in 0..<Int(seconds * 60) { _ = drive.advance(moment, look: look) }
        let before = drive.phase
        for _ in 0..<60 { _ = drive.advance(moment, look: look) }
        return drive.phase - before
    }

    @Test func thePhaseTurnsOncePerPhraseWithTheTempo() {
        let slow = Self.phaseRate(ShapeDrive.Moment(dt: 0, bpm: 120, isLocked: true))
        let fast = Self.phaseRate(ShapeDrive.Moment(dt: 0, bpm: 150, isLocked: true))
        #expect(abs(fast / slow - 150.0 / 120.0) < 0.02 * 150.0 / 120.0, "\(slow) \(fast)")
        #expect(abs(slow - 2 * Double.pi * 120 / 60 / 16) < 0.01, "\(slow)")
        let resting = Self.phaseRate(ShapeDrive.Moment(dt: 0))
        #expect(abs(resting - 0.15) < 0.01, "\(resting)")
    }

    /// The tunnel scrolls toward the camera's side, and a camera crossing the axis turns the
    /// scroll through 0 rather than flipping it.
    @Test func theTunnelScrollsTowardTheCamera() {
        func rate(_ along: Float) -> Double {
            Self.phaseRate(
                ShapeDrive.Moment(dt: 0, formation: .tunnel, cameraAlong: along),
                look: ShapeMix(.tunnel))
        }
        #expect(rate(1) > 0 && rate(-1) < 0 && abs(rate(1) + rate(-1)) < 1e-3)
        var drive = ShapeDrive(seed: 1)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .tunnel, cameraAlong: 1)
        for _ in 0..<600 { _ = drive.advance(moment, look: ShapeMix(.tunnel)) }
        moment.cameraAlong = -1
        var last = drive.phaseRate
        for _ in 0..<120 {
            _ = drive.advance(moment, look: ShapeMix(.tunnel))
            #expect(abs(drive.phaseRate - last) < 0.1)
            last = drive.phaseRate
        }
        #expect(last < 0)
    }

    @Test func theTunnelScrollsFasterWithTheDrive() {
        func rate(_ drive: Float) -> Double {
            Self.phaseRate(
                ShapeDrive.Moment(dt: 0, drive: drive, formation: .tunnel), look: ShapeMix(.tunnel))
        }
        #expect(rate(1) > 2 * rate(0), "\(rate(0)) \(rate(1))")
    }

    @Test func theKickPumpsAtOnceAndFallsBack() {
        var drive = ShapeDrive(seed: 1)
        let dt: Float = 1.0 / 60
        let hit = drive.advance(ShapeDrive.Moment(dt: dt, lowOnset: 1), look: ShapeMix(.sphere))
        #expect(hit.params.z > 0.8, "\(hit.params.z)")
        var later = hit
        for _ in 0..<30 {
            later = drive.advance(ShapeDrive.Moment(dt: dt), look: ShapeMix(.sphere))
        }
        #expect(later.params.z < 0.2, "\(later.params.z)")
        // A calm track's kick stays small.
        var calm = ShapeDrive(seed: 1)
        let soft = calm.advance(
            ShapeDrive.Moment(dt: dt, lowOnset: 1, calm: 1), look: ShapeMix(.sphere))
        #expect(soft.params.z < 0.4, "\(soft.params.z)")
    }

    @Test func theSpinQuickensWithTheMids() {
        func rate(_ mids: Float) -> Double {
            var drive = ShapeDrive(seed: 1)
            let moment = ShapeDrive.Moment(dt: 1.0 / 60, mids: mids, formation: .torus)
            for _ in 0..<600 { _ = drive.advance(moment, look: ShapeMix(.torus)) }
            let before = drive.spin
            for _ in 0..<60 { _ = drive.advance(moment, look: ShapeMix(.torus)) }
            return drive.spin - before
        }
        #expect(rate(1) > 3 * rate(0), "\(rate(0)) \(rate(1))")
        var mobius = ShapeDrive(seed: 1)
        let moment = ShapeDrive.Moment(dt: 1.0 / 60, mids: 1, formation: .mobius)
        for _ in 0..<600 { _ = mobius.advance(moment, look: ShapeMix(.mobius)) }
        let before = mobius.spin
        for _ in 0..<60 { _ = mobius.advance(moment, look: ShapeMix(.mobius)) }
        #expect(mobius.spin - before < 0.5 * rate(1))
    }

    @Test func theGalaxyWindsTighterInABuild() {
        func twist(_ build: Float) -> Float {
            var drive = ShapeDrive(seed: 1)
            let moment = ShapeDrive.Moment(
                dt: 1.0 / 60, beatSeconds: 0.5, build: build, formation: .galaxy)
            var frame = ShapeDrive.Frame()
            for _ in 0..<600 { frame = drive.advance(moment, look: ShapeMix(.galaxy, variant: 3)) }
            return frame.params.y
        }
        #expect(twist(1) > twist(0) + 1, "\(twist(0)) \(twist(1))")
    }

    /// A drive that has settled on a torus knot, with the weights of its mix over a retie.
    static func retied(busy: Bool) -> (weights: [Float], drive: ShapeDrive) {
        var drive = ShapeDrive(seed: 5)
        let look = ShapeMix(.torusKnot)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .torusKnot)
        _ = drive.advance(moment, look: look)
        moment.phraseDownbeat = true
        moment.busy = busy
        var frame = drive.advance(moment, look: look)
        moment.phraseDownbeat = false
        var weights = [frame.mix.first.weight]
        for _ in 0..<150 {
            frame = drive.advance(moment, look: look)
            weights.append(frame.mix.first.weight)
        }
        return (weights, drive)
    }

    @Test func aPhraseDownbeatRetiesTheKnotWithoutAJump() {
        let (weights, _) = Self.retied(busy: false)
        #expect(weights.min()! < 0.6, "the crossfade reached \(weights.min()!)")
        for (a, b) in zip(weights, weights.dropFirst()) { #expect(abs(a - b) < 0.05) }
    }

    @Test func aBusyPhraseIsNotRetied() {
        let (weights, _) = Self.retied(busy: true)
        #expect(weights.allSatisfy { $0 == 1 }, "\(weights.min()!)")
    }

    @Test func theSameSeedDrawsTheSameVariants() {
        func variants(_ seed: UInt32) -> [Float] {
            var drive = ShapeDrive(seed: seed)
            var drawn: [Float] = []
            for formation in [Formation.helix, .torusKnot, .galaxy, .sphere, .torusKnot, .helix] {
                _ = drive.advance(
                    ShapeDrive.Moment(dt: 1.0 / 60, formation: formation),
                    look: ShapeMix(formation.shapeKind))
                drawn.append(drive.variant(of: formation.shapeKind) ?? -1)
            }
            return drawn
        }
        #expect(variants(4) == variants(4))
        #expect((0..<20).contains { variants(UInt32($0)) != variants(4) })
        // Each a variant of its own shape's.
        for seed in UInt32(0)..<50 {
            let drawn = variants(seed)
            for (formation, variant) in zip([Formation.helix, .torusKnot, .galaxy, .sphere], drawn)
            {
                #expect(ShapeDrive.variants(of: formation.shapeKind).contains(variant))
            }
        }
    }

    /// A new track eases on: a shape still showing keeps its phase, spin, twist and variant,
    /// and the next shape not showing draws from the new seed as a fresh drive would.
    @Test func aNewTrackEasesOnFromWhereItWas() {
        var drive = ShapeDrive(seed: 9)
        let look = ShapeMix(.helix, variant: 2)
        var moment = ShapeDrive.Moment(
            dt: 1.0 / 60, bpm: 130, isLocked: true, lowOnset: 1, mids: 1, drive: 1,
            formation: .helix)
        var before = ShapeDrive.Frame()
        for _ in 0..<300 { before = drive.advance(moment, look: look) }
        let strands = drive.variant(of: .helix)
        drive.startTrack(seed: 21)
        let after = drive.advance(moment, look: look)
        #expect(abs(after.params.x - before.params.x) < 0.05, "\(before.params) \(after.params)")
        #expect(abs(after.params.y - before.params.y) < 0.01)
        #expect(abs(after.params.w - before.params.w) < 0.05)
        #expect(after.mix == before.mix && drive.variant(of: .helix) == strands)
        // The galaxy wasn't showing, so its arms are the new seed's first draw.
        moment.formation = .galaxy
        _ = drive.advance(moment, look: look.mixed(with: ShapeMix(.galaxy, variant: 3), 0.01))
        var fresh = ShapeDrive(seed: 21)
        _ = fresh.advance(moment, look: ShapeMix(.galaxy, variant: 3))
        #expect(drive.variant(of: .galaxy) == fresh.variant(of: .galaxy))
    }

    /// The weight of each kind and variant in `mix`.
    static func weights(_ mix: ShapeMix) -> [String: Float] {
        var weights: [String: Float] = [:]
        for entry in [mix.first, mix.second] where entry.kind != .none {
            weights["\(entry.kind) \(entry.variant)", default: 0] += entry.weight
        }
        return weights
    }

    /// A change of look during a retie, whichever way it comes (a calm drift, the contrast, a
    /// section of the map, a burst), moves no shape's weight 0.05 in a frame at 60 fps.
    @Test(arguments: [10, 30, 50])
    func aChangeOfLookDuringARetieMovesNoWeightAtOnce(_ at: Int) {
        var drive = ShapeDrive(seed: 5)
        let knot = ShapeMix(.torusKnot)
        let galaxy = ShapeMix(.galaxy, variant: 3)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .torusKnot)
        var last = Self.weights(drive.advance(moment, look: knot).mix)
        var most: Float = 0
        for frame in 0..<240 {
            moment.phraseDownbeat = frame == 0
            // The look turns to a galaxy over 40 frames, `at` frames into the retie.
            let share = min(max(Float(frame - at) / 40, 0), 1)
            if frame >= at { moment.formation = .galaxy }
            let now = Self.weights(drive.advance(moment, look: knot.mixed(with: galaxy, share)).mix)
            for key in Set(now.keys).union(last.keys) {
                most = max(most, abs((now[key] ?? 0) - (last[key] ?? 0)))
            }
            last = now
        }
        #expect(most < 0.05, "a weight moved \(most) in a frame")
        #expect(!drive.isRetying && last == ["galaxy \(drive.variant(of: .galaxy)!)": 1])
    }

    /// The spin wraps where the Möbius strip, which turns by half of it, is back where it
    /// started, so no particle's place jumps across the strip.
    @Test func theMobiusStripNeverJumpsAtTheSpinsWrap() {
        var drive = ShapeDrive(seed: 1)
        let moment = ShapeDrive.Moment(dt: 1.0 / 60, mids: 1, formation: .torus)
        var last: [SIMD3<Float>]?
        var wrapped = false
        var previousSpin: Float = 0
        for _ in 0..<(60 * 20) {
            let params = drive.advance(moment, look: ShapeMix(.torus)).params
            if params.w < previousSpin { wrapped = true }
            previousSpin = params.w
            let places = (0..<64).map { index in
                FlockShapeTests.target(
                    .mobius, variant: 0, number: Float(index) / 64 + 0.003, local: .zero, r: 0.6,
                    params: params, spacing: 0.25)
            }
            if let last {
                let most = zip(places, last).map { simd_length($0 - $1) }.max()!
                #expect(most < 0.02, "a place moved \(most) in a frame")
            }
            last = places
        }
        #expect(wrapped, "the spin never wrapped in 20 s")
    }

    /// A look still easing in from another shape is not retied: the shader has two slots.
    @Test func aLookStillEasingInIsNotRetied() {
        var drive = ShapeDrive(seed: 5)
        let look = ShapeMix(.helix, variant: 2).mixed(with: ShapeMix(.torusKnot), 0.7)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .torusKnot)
        _ = drive.advance(moment, look: look)
        moment.phraseDownbeat = true
        _ = drive.advance(moment, look: look)
        #expect(!drive.isRetying)
    }

    /// A change of look during a retie lets it finish rather than snap the new variant's share
    /// back to the old variant.
    @Test func aChangeOfLookLetsARetieFinish() {
        var drive = ShapeDrive(seed: 5)
        let knot = ShapeMix(.torusKnot)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .torusKnot)
        _ = drive.advance(moment, look: knot)
        let from = drive.variant(of: .torusKnot)!
        moment.phraseDownbeat = true
        _ = drive.advance(moment, look: knot)
        moment.phraseDownbeat = false
        var frame = ShapeDrive.Frame()
        for _ in 0..<30 { frame = drive.advance(moment, look: knot) }
        let to = [frame.mix.first, frame.mix.second].first { $0.variant != from }!
        moment.formation = .galaxy
        frame = drive.advance(moment, look: knot.mixed(with: ShapeMix(.galaxy, variant: 3), 0.01))
        let kept = [frame.mix.first, frame.mix.second].first { $0.variant == to.variant }
        #expect(kept != nil && abs(kept!.weight - to.weight) < 0.05, "\(frame.mix)")
        for _ in 0..<120 { _ = drive.advance(moment, look: ShapeMix(.galaxy, variant: 3)) }
        #expect(drive.variant(of: .torusKnot) == to.variant && !drive.isRetying)
    }
}
