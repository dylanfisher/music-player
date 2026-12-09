import Testing
import simd

@testable import Analysis
@testable import Visualizer

extension Tune {
    /// The default as the shaders read it.
    var initial: Float { Float(defaultValue) }
}

extension Orbs {
    /// The orbs `seconds` into a run at the default path speed and hue drift.
    mutating func update(_ features: LiveFeatures, at seconds: Float) {
        // A step long enough that the eased energy and pulse reach the features'.
        update(
            features, seconds: seconds, huePhase: seconds / Tune.hueDriftSeconds.initial, dt: 10,
            tuning: TuningValues())
    }
}

@Suite struct OrbsTests {
    static let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)

    /// An orb at the origin, radius 0.1, spinning about +z.
    private func orb(strength: Float = 1, pulse: Float = 0) -> Orb {
        Orb(
            center: SIMD4(0, 0, 0, 0.1), axis: SIMD4(0, 0, 1, strength),
            color: SIMD4(1, 1, 1, pulse), screen: SIMD4(0, 0, 0, pulse))
    }

    /// The force at `radii` orb radii out along +x, split into its outward and around parts.
    private func force(at radii: Float, _ orb: Orb) -> (outward: Float, around: Float) {
        let a = Orbs.acceleration(
            at: SIMD3(radii * orb.center.w, 0, 0), from: orb, tuning: TuningValues())
        return (a.x, a.y)
    }

    @Test func insideTheShellPushesOutAndBeyondItPullsIn() {
        #expect(force(at: Tune.orbShell.initial * 0.5, orb()).outward > 0)
        #expect(force(at: Tune.orbShell.initial * 2, orb()).outward < 0)
        #expect(abs(force(at: Tune.orbShell.initial, orb()).outward) < 1e-5)
    }

    @Test func itFallsOffSmoothlyWithDistance() {
        let near = force(at: Tune.orbShell.initial * 2, orb())
        let far = force(at: Tune.orbReach.initial * 3, orb())
        #expect(abs(far.outward) < abs(near.outward) / 100)
        #expect(abs(far.around) < abs(near.around) / 100)
        // No step anywhere: neighboring points a hundredth of a radius apart differ little.
        var previous = force(at: 0.01, orb())
        for step in 2...2000 {
            let next = force(at: Float(step) * 0.01, orb())
            #expect(abs(next.outward - previous.outward) < 0.2)
            #expect(abs(next.around - previous.around) < 0.2)
            previous = next
        }
    }

    @Test func itTurnsParticlesAboutItsAxis() {
        // About +z, a particle on +x is pushed toward +y, and one on +y toward −x.
        #expect(force(at: Tune.orbShell.initial, orb()).around > 0)
        let onY = Orbs.acceleration(
            at: SIMD3(0, Tune.orbShell.initial * 0.1, 0), from: orb(), tuning: TuningValues())
        #expect(onY.x < 0)
        #expect(abs(onY.z) < 1e-6)
    }

    @Test func anOnsetKicksParticlesOutward() {
        for radii: Float in [1, Tune.orbShell.initial, Tune.orbShell.initial * 2] {
            #expect(force(at: radii, orb(pulse: 1)).outward > force(at: radii, orb()).outward)
        }
    }

    @Test func strengthScalesTheForce() {
        let weak = force(at: Tune.orbShell.initial * 2, orb(strength: 0.5))
        let strong = force(at: Tune.orbShell.initial * 2, orb(strength: 1))
        #expect(abs(strong.outward - 2 * weak.outward) < 1e-5)
        #expect(abs(strong.around - 2 * weak.around) < 1e-5)
    }

    /// A frame with the same layout makes no new arrays: the bands and onsets keep their
    /// storage.
    @Test func aFrameKeepsTheActiveArrays() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 1)
        let bands = orbs.bands.withUnsafeBufferPointer { $0.baseAddress }
        let onsets = orbs.onsets.withUnsafeBufferPointer { $0.baseAddress }
        orbs.update(Self.quiet, at: 2)
        #expect(orbs.bands.withUnsafeBufferPointer { $0.baseAddress } == bands)
        #expect(orbs.onsets.withUnsafeBufferPointer { $0.baseAddress } == onsets)
    }

    @Test func withNothingTappedTheyIdle() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 5)
        for orb in orbs.orbs {
            #expect(orb.axis.w == Tune.idleStrength.initial)
            #expect(orb.center.w == Tune.orbRadius.initial)
            #expect(orb.color.w == 0)
        }
    }

    @Test func eachFollowsItsBandsAndJumpsWithItsOnset() {
        var bands = SIMD16<Float>.zero
        for band in Orbs.lowBands { bands[band] = 0.8 }
        var orbs = Orbs()
        orbs.update(
            LiveFeatures(bands: bands, level: 0.5, onsets: .zero, isTapped: true), at: 5)
        let loud = orbs.orbs
        #expect(loud[0].axis.w > Tune.idleStrength.initial)
        #expect(loud[0].center.w > Tune.orbRadius.initial)
        #expect(loud[1].axis.w == Tune.idleStrength.initial)
        orbs.update(
            LiveFeatures(bands: bands, level: 0.5, onsets: SIMD3(1, 0, 0), isTapped: true),
            at: 5)
        #expect(orbs.orbs[0].axis.w > loud[0].axis.w)
        #expect(orbs.orbs[0].center.w > loud[0].center.w)
        #expect(orbs.orbs[0].color.w == 1)
        #expect(orbs.orbs[3].color.w == 0)
    }

    @Test func theyMoveSlowlyInsideTheBoundsAndStaySpreadOut() {
        var orbs = Orbs()
        orbs.update(Self.quiet, at: 0)
        var previous = orbs.orbs
        for step in 1...6000 {
            // Steps as long as the time between them, since the arrangement's turn adds up.
            let seconds = Float(step) / 10
            orbs.update(
                Self.quiet, seconds: seconds, huePhase: seconds / Tune.hueDriftSeconds.initial,
                dt: 0.1, tuning: TuningValues())
            for (orb, before) in zip(orbs.orbs, previous) {
                let center = SIMD3(orb.center.x, orb.center.y, orb.center.z)
                #expect(simd_length(center) < FlockRenderer.sphereRadius)
                // Under 0.2 units a second.
                let moved = simd_distance(
                    center, SIMD3(before.center.x, before.center.y, before.center.z))
                #expect(moved < 0.02)
                #expect(abs(simd_length(SIMD3(orb.axis.x, orb.axis.y, orb.axis.z)) - 1) < 1e-4)
            }
            let middle =
                orbs.orbs.reduce(SIMD3<Float>.zero) {
                    $0 + SIMD3($1.center.x, $1.center.y, $1.center.z)
                }
                / Float(orbs.orbs.count)
            #expect(simd_length(middle) < 0.2)
            previous = orbs.orbs
        }
    }

    /// Around a blue base hue with a narrow band and step, the orbs stay blue to violet.
    @Test func thePaletteIsRelatedHuesNotARainbow() {
        var tuning = TuningValues()
        tuning[.baseHue] = 0.6
        tuning[.hueBand] = 0.08
        tuning[.hueStep] = 0.045
        var orbs = Orbs()
        for minute in 0..<20 {
            let seconds = Float(minute) * 60
            orbs.update(
                Self.quiet, seconds: seconds, huePhase: seconds / Tune.hueDriftSeconds.initial,
                dt: 10, tuning: tuning)
            for orb in orbs.orbs {
                // Blue to violet: blue always leads, green never does.
                #expect(orb.color.z >= orb.color.x)
                #expect(orb.color.z > orb.color.y)
            }
        }
    }

    /// An onset's burst shows at once, but the orb's size and push follow it over the attack.
    @Test func anOnsetEasesTheShapeButNotTheBurst() {
        var orbs = Orbs()
        let tuning = TuningValues()
        orbs.update(Self.quiet, seconds: 1, huePhase: 0, dt: 1.0 / 120, tuning: tuning)
        let rest = orbs.orbs[0].center.w
        let kicked = LiveFeatures(bands: .zero, level: 0, onsets: SIMD3(1, 0, 0), isTapped: true)
        orbs.update(kicked, seconds: 1, huePhase: 0, dt: 1.0 / 120, tuning: tuning)
        let full = Tune.orbRadius.initial * (1 + Tune.onsetSwell.initial)
        #expect(orbs.orbs[0].color.w == 1)
        #expect(orbs.orbs[0].screen.w > 0 && orbs.orbs[0].screen.w < 0.3)
        #expect(orbs.orbs[0].center.w > rest && orbs.orbs[0].center.w < rest + (full - rest) * 0.3)
        for _ in 0..<60 {
            orbs.update(kicked, seconds: 1, huePhase: 0, dt: 1.0 / 120, tuning: tuning)
        }
        #expect(abs(orbs.orbs[0].center.w - full) < 1e-4)
    }

    /// From 2 to 8 orbs, the bands are all covered once, in order, the low orbs first with the
    /// low onset, and the corners spread evenly about the center.
    @Test(arguments: Orbs.fewest...Orbs.most)
    func anyCountSpreadsTheBandsAndCorners(_ count: Int) {
        var tuning = TuningValues()
        tuning[.orbCount] = Double(count)
        var orbs = Orbs()
        orbs.update(Self.quiet, seconds: 1, huePhase: 0, dt: 1, tuning: tuning)
        #expect(orbs.orbs.count == count)
        #expect(orbs.bands.flatMap { Array($0) } == Array(0..<16), "\(orbs.bands)")
        #expect(orbs.onsets.first == 0 && orbs.onsets == orbs.onsets.sorted())
        #expect(orbs.onsets.last == (count >= 3 ? 2 : 1))
        let corners = Orbs.corners(count)
        let middle = corners.reduce(SIMD3<Float>.zero, +) / Float(count)
        #expect(simd_length(middle) < 0.02, "\(middle)")
        var nearest: [Float] = []
        for (i, a) in corners.enumerated() {
            nearest.append(
                corners.enumerated().filter { $0.offset != i }.map { simd_distance(a, $0.element) }
                    .min()!)
        }
        // Evenly enough: no orb much closer to its nearest than another.
        #expect(nearest.min()! > 0.75 * nearest.max()!, "\(nearest)")
    }

    @Test func fourOrbsFollowTheGroupsAsBefore() {
        let orbs = Orbs()
        #expect(orbs.bands == [0..<5, 5..<8, 8..<11, 11..<16])
        #expect(orbs.onsets == [0, 1, 1, 2])
    }

    /// Steps `orbs` for `seconds` at 60 a second from `start`, `count` orbs in `arrangement`,
    /// and gives each step's orbs.
    static func run(
        _ orbs: inout Orbs, from start: Float, seconds: Float, count: Int,
        arrangement: OrbArrangement = .paths, atOnce: Bool = false
    ) -> [[Orb]] {
        var steps: [[Orb]] = []
        let loud = LiveFeatures(
            bands: SIMD16(repeating: 0.6), level: 0.6, onsets: .zero, isTapped: true)
        for step in 0..<Int(seconds * 60) {
            orbs.update(
                loud, seconds: start + Float(step) / 60, huePhase: 0, dt: 1.0 / 60,
                tuning: TuningValues(), count: count, arrangement: arrangement,
                atOnce: atOnce && step == 0)
            steps.append(orbs.orbs)
        }
        return steps
    }

    /// An orb leaving shrinks and loses its pull over the fade time, then is dropped; a new
    /// one grows from nothing; none jumps.
    @Test func orbsComeAndGoWithoutAJolt() {
        var orbs = Orbs()
        _ = Self.run(&orbs, from: 0, seconds: 1, count: 6)
        let settled = Self.run(&orbs, from: 1, seconds: 3, count: 6).last!
        let leaving = Self.run(&orbs, from: 4, seconds: Tune.orbFade.initial + 0.1, count: 4)
        let strengths = leaving.compactMap { $0.count > 5 ? $0[5].axis.w : nil }
        #expect(strengths.count > 100, "dropped after \(strengths.count) steps")
        #expect(strengths.first! > 0.9 * settled[5].axis.w)
        for (before, after) in zip(strengths, strengths.dropFirst()) {
            #expect(after <= before && before - after < 0.05 * settled[5].axis.w)
        }
        #expect(leaving.last!.count == 4)
        let growing = Self.run(&orbs, from: 7, seconds: 0.1, count: 5)
        #expect(growing.first!.count == 5)
        #expect(growing.first![4].axis.w < 0.05 * settled[4].axis.w)
        for (before, after) in zip(leaving, leaving.dropFirst()) {
            for index in 0..<after.count {
                #expect(simd_distance(before[index].position, after[index].position) < 0.02)
            }
        }
    }

    /// Under a burst the count changes at once.
    @Test func atOnceTheCountChangesInOneStep() {
        var orbs = Orbs()
        _ = Self.run(&orbs, from: 0, seconds: 1, count: 4)
        let steps = Self.run(&orbs, from: 1, seconds: 0.05, count: 7, atOnce: true)
        #expect(steps.first!.count == 7)
        #expect(orbs.presence[6] == 1)
    }

    /// A ring lies in a plane, a line on a line, once the change to it is done; the change
    /// moves no orb in a jump.
    @Test func ringsAndLinesHoldTheirShape() {
        var orbs = Orbs()
        _ = Self.run(&orbs, from: 0, seconds: 1, count: 5)
        let toRing = Self.run(&orbs, from: 1, seconds: 3, count: 5, arrangement: .ring)
        for (before, after) in zip(toRing, toRing.dropFirst()) {
            for index in after.indices {
                #expect(simd_distance(before[index].position, after[index].position) < 0.02)
            }
        }
        let ring = toRing.last!.map(\.position)
        let normal = simd_normalize(simd_cross(ring[1] - ring[0], ring[2] - ring[0]))
        for point in ring { #expect(abs(simd_dot(point - ring[0], normal)) < 0.02) }
        let line = Self.run(&orbs, from: 4, seconds: 3, count: 5, arrangement: .line).last!
            .map(\.position)
        let along = simd_normalize(line[4] - line[0])
        for point in line {
            let off = (point - line[0]) - simd_dot(point - line[0], along) * along
            #expect(simd_length(off) < 0.02)
        }
    }
}
