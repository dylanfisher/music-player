import Analysis
import TestSupport
import Testing
import simd

@testable import Choreography

/// The shape library on the GPU and in its parts (ADR 0260): each formation takes the flock to
/// its shape, a weight of 0 costs nothing, a variant crossfades without a jump.
@Suite(.largeStack) struct FlockShapeTests {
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
        // The audio-reactive kinds are mirrored where the GPU tests use them, in
        // VisualizerTests' `FlockShapeTests.target`.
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

    /// A held shape is no clump: on hard techno with the occupancy held under the clump line,
    /// the director unclumps the ribbons but not a torus knot, whose particles each keep their
    /// own place on a thin curve.
    @Test func aHeldShapeIsNoClump() {
        func unclumps(_ formation: Formation) -> Int {
            var director = Director()
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            var shaping = AudioShaping()
            let fps = 60.0
            for index in 0..<Int(60 * fps) {
                let features = shaping.features(
                    live: DirectorTests.hard(Double(index) / fps), mode: .live,
                    smoothingSeconds: 0.3, dt: 1 / fps)
                _ = director.step(
                    features: features, occupancy: 0.03, dt: Float(1 / fps), base: base)
            }
            return director.log.lines.filter { $0.contains("unclump") }.count
        }
        #expect(unclumps(.ribbons) > 0)
        #expect(unclumps(.torusKnot) == 0)
    }

    /// The places' numbers keep every bit at 2 million particles and cover the unit square
    /// evenly: in 64 by 64 cells the fullest holds under 3% more than the emptiest, where
    /// independent hashes would vary by a third.
    @Test func thePlacesCoverEvenlyAtTwoMillion() {
        let count = 2_000_000
        var cells = [Int](repeating: 0, count: 64 * 64)
        for id in 0..<count {
            let h = Self.numbers(UInt32(id))
            cells[min(Int(h.y * 64), 63) * 64 + min(Int(h.x * 64), 63)] += 1
        }
        let (least, most) = (cells.min()!, cells.max()!)
        #expect(Float(most) < 1.03 * Float(least), "\(least) to \(most)")
    }

    /// The torus's places are even by area: its outer half, the longer, holds its share of
    /// the surface, 0.5 + r / (π R), not half.
    @Test func theTorusIsEvenByArea() {
        var outer = 0
        let count = 200_000
        for id in 0..<count {
            let place = Self.target(
                .torus, variant: 0, id: UInt32(id), local: .zero, r: 1, params: .zero,
                spacing: 0.25)
            if simd_length(SIMD2(place.y, place.z)) > 0.55 { outer += 1 }
        }
        let share = Float(outer) / Float(count)
        #expect(abs(share - (0.5 + 0.2 / (0.55 * .pi))) < 0.005, "\(share)")
    }

    /// A torus knot's places are even along its length: in 20 stretches of equal length, none
    /// holds 5% more or less than its share.
    @Test(arguments: 0..<5)
    func theKnotIsEvenAlongItsLength(_ variant: Int) {
        let knots: [SIMD2<Float>] = [[2, 3], [3, 2], [2, 5], [3, 4], [3, 5]]
        let knot = knots[variant]
        func point(_ t: Float) -> SIMD3<Float> {
            let rho = 0.5 + 0.22 * cos(knot.y * t)
            return SIMD3(0.22 * sin(knot.y * t), rho * cos(knot.x * t), rho * sin(knot.x * t))
        }
        // The length up to each of 4,000 steps of the parameter.
        let steps = 4000
        var lengths = [Float](repeating: 0, count: steps + 1)
        for step in 1...steps {
            let t = 2 * Float.pi * Float(step) / Float(steps)
            let before = 2 * Float.pi * Float(step - 1) / Float(steps)
            lengths[step] = lengths[step - 1] + simd_length(point(t) - point(before))
        }
        var bins = [Int](repeating: 0, count: 20)
        let count = 100_000
        for id in 0..<count {
            let fast = simd_length(SIMD2(0.22 * knot.y, 0.72 * knot.x))
            let slow = simd_length(SIMD2(0.22 * knot.y, 0.28 * knot.x))
            let t = Self.even(Self.numbers(UInt32(id)).x, (fast - slow) / (fast + slow), knot.y)
            let step = min(max(Int(t / (2 * .pi) * Float(steps)), 0), steps)
            bins[min(Int(lengths[step] / lengths[steps] * 20), 19)] += 1
        }
        let share = Float(count) / 20
        #expect(bins.allSatisfy { abs(Float($0) / share - 1) < 0.05 }, "\(knot): \(bins)")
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
        let both: [Formation] = [
            .helix, .galaxy, .sphere, .torus, .cymatics,
        ]
        for formation in both {
            #expect(calm.contains(formation) && hard.contains(formation), "\(formation)")
        }
        for formation in [Formation.torusKnot, .tunnel, .subFlocks] {
            #expect(hard.contains(formation), "\(formation): \(hard)")
        }
        for formation in [Formation.mobius, .waveTerrain, .fountain] {
            #expect(calm.contains(formation), "\(formation): \(calm)")
        }
        // The spectrum landscape waits for the owner's word.
        #expect(!calm.contains(.landscape) && !hard.contains(.landscape))
        // The attractor and the nova wait for the organic pass.
        for formation in Formation.awaitingOrganicPass {
            #expect(!calm.contains(formation) && !hard.contains(formation), "\(formation)")
        }
    }
}

/// The shape mix's arithmetic.
@Suite(.largeStack) struct ShapeMixTests {
    let knot = ShapeMix(.torusKnot, variant: 2)
    let galaxy = ShapeMix(.galaxy, variant: 3)

    /// A thin shape's held particles have their light divided by how many crowd onto how
    /// little of the frame, so they don't stack to white; a shape that covers more keeps it,
    /// and halving the share held doubles the light each keeps until it is whole.
    @Test func aThinShapesLightIsDividedByItsCrowding() {
        #expect(ShapeKind.helix.light(share: 0.5, nova: 0) < 0.5)
        #expect(ShapeKind.sphere.light(share: 0.5, nova: 0) == 1)
        #expect(ShapeKind.tunnel.light(share: 1, nova: 0) == 1)
        let full = ShapeKind.torusKnot.light(share: 1, nova: 0)
        #expect(abs(ShapeKind.torusKnot.light(share: 0.5, nova: 0) - min(2 * full, 1)) < 1e-6)
    }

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

    /// A change of look that starts while another still eases holds three shapes for two
    /// slots: the new one waits until the weakest old one has faded, so no weight falls
    /// faster than the change eases, or moves 0.05 in a frame at 60 fps; on Look Ease's slow
    /// start (ADR 0439) and on the smoothstep of Look Ease 0.
    @Test(arguments: [0.3, 0.5, 0.7] as [Float], [true, false])
    func aChangeStartedMidChangeDropsNoShapeAtOnce(_ at: Float, slow: Bool) {
        var looks = LookDirector()
        looks.slowStart = slow
        var random = SeededRandom(seed: 1)
        func hold(_ formation: Formation) {
            var look = Look.start
            look.formation = formation
            _ = looks.hold(look, over: 2, random: &random)
        }
        hold(.helix)
        looks.step(dt: 2)
        hold(.torusKnot)
        looks.step(dt: 2 * at)
        hold(.galaxy)
        let dt: Float = 1.0 / 60
        // The most the ease over 2 s moves in a frame: its slope at the middle, 1.875 for
        // smootherstep, 1.5 for smoothstep.
        let ease = (slow ? 1.875 : 1.5) * dt / 2
        var last = ShapeDriveTests.weights(looks.shape.shapes)
        var (fall, move): (Float, Float) = (0, 0)
        for _ in 0..<150 {
            looks.step(dt: dt)
            let now = ShapeDriveTests.weights(looks.shape.shapes)
            for key in Set(now.keys).union(last.keys) {
                let step = (now[key] ?? 0) - (last[key] ?? 0)
                (fall, move) = (max(fall, -step), max(move, abs(step)))
            }
            last = now
        }
        #expect(fall <= ease + 1e-4, "a weight fell \(fall) in a frame")
        #expect(move < 0.05, "a weight moved \(move) in a frame")
        #expect(last == ["galaxy 3.0": 1])
    }
}

/// What the music does to the shapes.
@Suite(.largeStack) struct ShapeDriveTests {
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

    /// After a retie a change of look interrupted, the incoming shape becomes whole over about
    /// a second, not in under half of one.
    @Test func theIncomingShapeRisesOverASecond() {
        var drive = ShapeDrive(seed: 5)
        var moment = ShapeDrive.Moment(dt: 1.0 / 60, formation: .torusKnot)
        _ = drive.advance(moment, look: ShapeMix(.torusKnot))
        moment.phraseDownbeat = true
        _ = drive.advance(moment, look: ShapeMix(.torusKnot))
        (moment.phraseDownbeat, moment.formation) = (false, .galaxy)
        let galaxy = ShapeMix(.galaxy, variant: 3)
        let weights = (0..<180).map { _ in
            Self.weights(drive.advance(moment, look: galaxy).mix).filter {
                $0.key.hasPrefix("galaxy")
            }
            .values.reduce(0, +)
        }
        let first = weights.firstIndex { $0 > 0 }!
        #expect(abs(weights[first + 30] - 0.5) < 0.05, "\(weights[first + 30]) at 0.5 s")
        #expect(weights[first + 54] < 1 && weights[first + 62] == 1)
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
                    .mobius, variant: 0, id: UInt32(index * 977), local: .zero, r: 0.6,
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
