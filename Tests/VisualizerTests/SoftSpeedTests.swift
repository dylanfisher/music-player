import Foundation
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The soft speed limits' step (ADR 0294), `softSpeed` run on its own in a probe kernel.
@Suite(.serialized, .largeStack) struct SoftSpeedTests {
    let harness: SwarmHarness

    init() throws { harness = try SwarmHarness() }

    /// The uniforms with Speed Headroom 2, Speed Knee 0.7 and the force scale at 1, so the
    /// flock's pace is its top speed.
    func uniforms() -> FlockUniforms {
        var uniforms = harness.uniforms()
        uniforms.limits.x = 2
        uniforms.softSpeed.x = 0.7
        uniforms.softSpeed.y = 1
        return uniforms
    }

    /// Each particle's velocity after `steps` steps of `dt` from `start` along x, pushed by
    /// `push`, with its top speed and lowest at `limits`, its ceiling `ceiling` times the top,
    /// or Speed Headroom at 0, and a hit lighting it `struck`.
    func stepped(
        _ particles: [(start: Float, push: SIMD3<Float>, dt: Float, steps: Int)],
        limits: SIMD2<Float>, ceiling: Float = 0, struck: Float = 0,
        uniforms: FlockUniforms? = nil
    ) throws -> [SIMD4<Float>] {
        var u = uniforms ?? self.uniforms()
        let starts = try harness.buffer(particles.map { SIMD4($0.start, 0, 0, $0.dt) })
        let pushes = try harness.buffer(particles.map { SIMD4($0.push, Float($0.steps)) })
        let bounds = try harness.buffer(
            particles.map { _ in SIMD4<Float>(limits.x, limits.y, ceiling, struck) })
        return try harness.vectors(particles.count, kernel: "probeSoftSpeed") { encoder, out in
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(starts, offset: 0, index: 1)
            encoder.setBuffer(pushes, offset: 0, index: 2)
            encoder.setBuffer(bounds, offset: 0, index: 3)
            encoder.setBuffer(out, offset: 0, index: 4)
        }
    }

    /// A fast particle a few steps of a float under its ceiling, or pushed past it however
    /// hard, moves on at the ceiling. The first three are places where fast math rounded the
    /// speed over the room to 1 or past it, where `atanh` has no number; the hard pushes are
    /// past what its `tanh` takes, about 44. Fails without either clamp in `softSpeed`: the
    /// speed is then 0 for the first three, or for the pushes.
    @Test func neitherTheCeilingNorAHardPushStopsAFastParticle() throws {
        var u = uniforms()
        u.softSpeed = SIMD4(0.3337077, 0.22458185, 0.45, 1)
        // The velocity, the push along it, the top, the ceiling over it and the hit's light.
        var cases: [(v: SIMD3<Float>, push: Float, top: Float, ceiling: Float, struck: Float)] = [
            (SIMD3(-0.1716209, -2.976316, -2.5957859), 0, 2.4567199, 1.6090462, 0.46896347),
            (SIMD3(-1.6756704, -0.86071336, 0.33426064), 0, 1.5814276, 1.2098087, 0.45124596),
            (SIMD3(1.3931968, 0.41495964, 1.3708892), 0, 1.1726444, 1.7039529, 0.040631235),
        ]
        for top: Float in [0.05, 0.45, 3] {
            for ceiling: Float in [0.25, 0.5, 2] {
                for push: Float in [1e3, 1e4, 1e6] {
                    cases.append((SIMD3(0.1 * top, 0, 0), push, top, ceiling, 0))
                }
            }
        }
        let starts = try harness.buffer(cases.map { SIMD4($0.v, 1.0 / 60) })
        let pushes = try harness.buffer(
            cases.map { SIMD4($0.push * simd_normalize($0.v), 1) })
        let bounds = try harness.buffer(
            cases.map { SIMD4<Float>($0.top, 0, $0.ceiling, $0.struck) })
        let stepped = try harness.vectors(cases.count, kernel: "probeSoftSpeed") { encoder, out in
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(starts, offset: 0, index: 1)
            encoder.setBuffer(pushes, offset: 0, index: 2)
            encoder.setBuffer(bounds, offset: 0, index: 3)
            encoder.setBuffer(out, offset: 0, index: 4)
        }
        for (one, moved) in zip(cases, stepped) {
            let share = moved.w / (one.ceiling * one.top)
            #expect(share > 0.7 && share < 1.001, "\(one): \(share) of the ceiling")
        }
    }

    /// A steady push settles at one speed whatever the frame rate, under the ceiling, faster
    /// for a harder push; below the knee a push passes unchanged. Fails with the decay's
    /// share of the push taken as 1, the plain step.
    @Test func aSteadyPushSettlesAlikeAtAnyFrameRate() throws {
        let pushes: [Float] = [0.5, 2, 10, 100]
        let rates: [Float] = [30, 60, 120]
        let particles = pushes.flatMap { push in
            rates.map { rate in
                (
                    start: Float(0.3), push: SIMD3<Float>(push, 0, 0), dt: 1 / rate,
                    steps: Int(5 * rate)
                )
            }
        }
        let speeds = try stepped(particles, limits: SIMD2(0.45, 0)).map(\.w)
        for (index, push) in pushes.enumerated() {
            let settled = Array(speeds[(index * rates.count)..<((index + 1) * rates.count)])
            let spread = (settled.max()! - settled.min()!) / settled.max()!
            #expect(spread < 1e-3, "push \(push): \(settled)")
            #expect(settled.allSatisfy { $0 <= 2 * 0.45 + 1e-4 }, "push \(push): \(settled)")
        }
        let first = speeds.enumerated().filter { $0.offset % rates.count == 0 }.map(\.element)
        #expect(first == first.sorted() && Set(first).count == first.count, "\(first)")
        // From 0.1, ten steps of 1 u/s² at 60 fps stay under the knee, 0.315.
        let under = try stepped(
            [(start: 0.1, push: SIMD3(1, 0, 0), dt: 1.0 / 60, steps: 10)], limits: SIMD2(0.45, 0))
        #expect(abs(under[0].w - (0.1 + 10.0 / 60)) < 1e-5, "\(under[0].w)")
    }

    /// A particle under the lowest speed eases up to it instead of being lifted at once; one
    /// past the ceiling, after the top speed fell, eases down to it. Fails with either set to
    /// its limit in one step.
    @Test func theLimitsEaseTheSpeedInOverAFewFrames() throws {
        let one = try stepped(
            [
                (start: 0.01, push: .zero, dt: 1.0 / 60, steps: 1),
                (start: 0.9, push: .zero, dt: 1.0 / 60, steps: 1),
            ], limits: SIMD2(0.1, 0.15))
        #expect(one[0].w > 0.01 && one[0].w < 0.14, "\(one[0].w)")
        #expect(one[1].w > 0.25, "\(one[1].w)")
        let second = try stepped(
            [
                (start: 0.01, push: .zero, dt: 1.0 / 60, steps: 60),
                (start: 0.9, push: .zero, dt: 1.0 / 60, steps: 60),
            ], limits: SIMD2(0.1, 0.15))
        #expect(abs(second[0].w - 0.15) < 1e-3, "\(second[0].w)")
        #expect(second[1].w <= 0.2 + 1e-4, "\(second[1].w)")
    }

    /// A force across the velocity turns a particle whole at any top speed; along it, it
    /// speeds the particle up by the top speed over the panel's (0.45 here), up to whole: a
    /// top raised past the panel's doesn't strengthen it. Fails with the scale on the whole
    /// force, or without its cap at 1.
    @Test func aForceTurnsWholeAndSpeedsUpByTheTopSpeed() throws {
        let dt: Float = 1.0 / 60
        func moved(_ push: SIMD3<Float>, top: Float) throws -> SIMD4<Float> {
            try stepped([(start: 0.05, push: push, dt: dt, steps: 1)], limits: SIMD2(top, 0))[0]
        }
        for top: Float in [0.1, 0.45] {
            #expect(try abs(moved(SIMD3(0, 1, 0), top: top).y - dt) < 1e-6, "top \(top)")
        }
        let slow = try moved(SIMD3(1, 0, 0), top: 0.1).x - 0.05
        let fast = try moved(SIMD3(1, 0, 0), top: 0.45).x - 0.05
        let raised = try moved(SIMD3(1, 0, 0), top: 0.9).x - 0.05
        #expect(abs(fast - dt) < 1e-6, "\(fast)")
        #expect(abs(raised - dt) < 1e-6, "\(raised)")
        #expect(abs(slow - dt * 0.1 / 0.45) < 1e-6, "\(slow)")
    }

    /// Under the soft limits most particles stop at their top speed, as under the hard clamp,
    /// and about a quarter may run past it, a few up to Speed Headroom times it (2 here). A
    /// hit's or a scatter's lift raises every top, and a fast particle's room past the unlifted
    /// top counts toward it: lifted 1.5 times, none runs past 2 times the unlifted top; lifted 8
    /// times, past the lifted top. Fails with every particle's ceiling at the headroom, or with
    /// the lift not taken out of a fast particle's room.
    @Test func mostStopAtTheTopAndAFewMayRunToTheHeadroom() throws {
        let count = 4096
        func ceilings(lifted: Float) throws -> [Float] {
            var u = uniforms()
            let lifts = try harness.buffer([Float](repeating: lifted, count: count))
            return try harness.vectors(count, kernel: "probeSoftCeiling") { encoder, out in
                encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(lifts, offset: 0, index: 1)
                encoder.setBuffer(out, offset: 0, index: 2)
            }.map(\.x).sorted()
        }
        let unlifted = try ceilings(lifted: 1)
        let fast = Float(unlifted.filter { $0 > 1 }.count) / Float(count)
        #expect(fast > 0.2 && fast < 0.3, "\(fast)")
        #expect(unlifted[count / 2] == 1, "\(unlifted[count / 2])")
        #expect(unlifted.last! > 1.9 && unlifted.last! <= 2 + 1e-4, "\(unlifted.last!)")
        let scattered = try ceilings(lifted: 1.5)
        #expect(scattered.last! * 1.5 <= 2 + 1e-4 && scattered.last! > 1.2, "\(scattered.last!)")
        let hit = try ceilings(lifted: 8)
        #expect(hit.allSatisfy { $0 == 1 }, "\(hit.last!)")
    }

    /// The bulk's ceiling is the flock's pace, Force Scale times the top, so calm music, which
    /// lowers the force scale, slows the bulk; the fast few still run up to Speed Headroom times
    /// the top, along the square of their pick, so fewer the further. Fails with the bulk's
    /// ceiling the top (`pace` at 1 in `softCeiling`), or with the fast ceilings spread evenly,
    /// which ran a loud flock looser (`theSlimeGathersTheFlockIntoVeins` 0.707 against 0.701).
    @Test func theBulkStopsAtThePaceAndTheFewSpreadToTheHeadroom() throws {
        let count = 4096
        var u = uniforms()
        u.softSpeed.y = 0.5
        let lifts = try harness.buffer([Float](repeating: 1, count: count))
        let ceilings = try harness.vectors(count, kernel: "probeSoftCeiling") { encoder, out in
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(lifts, offset: 0, index: 1)
            encoder.setBuffer(out, offset: 0, index: 2)
        }.map(\.x).sorted()
        #expect(ceilings[count / 2] == 0.5, "\(ceilings[count / 2])")
        #expect(ceilings.last! > 1.9 && ceilings.last! <= 2 + 1e-4, "\(ceilings.last!)")
        // Along the square from 0.5 to 2, the fast eighth's lowest is about 0.875; evenly, 1.25.
        let fastest = ceilings[count * 7 / 8]
        #expect(fastest > 0.8 && fastest < 0.95, "\(fastest)")
    }

    /// The bulk is held as the hard clamp holds it, with the flock's pace for the top and no
    /// knee below it: at Force Scale 1, a particle of the bulk pushed steadily settles at the top
    /// speed, 0.45, whether the push is weak or strong, and one a little under the lowest speed
    /// is lifted to it in a step. Fails with the knee below the pace for the bulk too (the bulk's
    /// branch in `softSpeed` dropped): pushes of 0.5 and 2 then settle at 0.373 and 0.444. Fails
    /// with the bulk's floor eased as the fast few's: 0.071 after a step from 0.06 toward 0.15;
    /// that ease ran hard music's tunnel tighter (`hardTechnoStaysTightWithoutCollapsing` 0.1170
    /// against its 0.12 floor).
    @Test func theBulkIsHeldAsTheHardClampHoldsIt() throws {
        let pushes: [Float] = [0.5, 2]
        let settled = try stepped(
            pushes.map { (start: 0.3, push: SIMD3($0, 0, 0), dt: 1.0 / 60, steps: 300) },
            limits: SIMD2(0.45, 0), ceiling: 1
        ).map(\.w)
        for (push, speed) in zip(pushes, settled) {
            #expect(abs(speed - 0.45) < 1e-5, "push \(push): \(speed)")
        }
        let lifted = try stepped(
            [(start: 0.06, push: .zero, dt: 1.0 / 60, steps: 1)], limits: SIMD2(0.45, 0.15),
            ceiling: 1)
        #expect(abs(lifted[0].w - 0.15) < 1e-5, "\(lifted[0].w)")
    }

    /// A fast particle keeps a hit's speed longer than one whose ceiling is barely past the
    /// pace: from the same speed past the knee, with no push and a hit lighting both, a quarter
    /// of a second on, one whose ceiling is twice the pace keeps more than twice the excess.
    /// Fails with every particle's drive decaying at `softRate` (the cube of pace over ceiling
    /// taken as 1, or `struck` as 0): the lower ceiling's `tanh` then keeps more. Unstruck, a
    /// push settles where the old drag puts it, which `aSteadyPushSettlesAlikeAtAnyFrameRate`
    /// holds at a ceiling twice the pace.
    @Test func aFastParticleKeepsItsSpeedLongerThanTheBulk() throws {
        let top: Float = 0.45
        let knee = 0.7 * top
        let speeds = try [Float(1.001), 2].map { ceiling in
            try stepped(
                [(start: 0.42, push: .zero, dt: 1.0 / 60, steps: 15)], limits: SIMD2(top, 0),
                ceiling: ceiling, struck: 1)[0].w
        }
        #expect(speeds[1] - knee > 2 * (speeds[0] - knee), "\(speeds)")
    }

    /// On calm music, at Force Scale 0.5, a fast particle coasts with no hit lighting it: from
    /// the same speed past the knee, with no push, a quarter of a second on, one whose ceiling
    /// is twice the pace keeps more than twice the excess of one whose ceiling is barely past
    /// it. Fails with
    /// `softCoastCalm` at 0, where only a hit's speed coasts and a calm flock's fast few
    /// stayed in the bulk (`calmStaysUnderTheCeilingAndAFewStillRun`'s fastest 0.586 against
    /// 0.9).
    @Test func aCalmFlocksFastFewCoastWithoutAHit() throws {
        let top: Float = 0.45
        var calm = uniforms()
        calm.softSpeed.y = 0.5
        let knee = 0.7 * 0.5 * top
        let speeds = try [Float(0.501), 1].map { ceiling in
            try stepped(
                [(start: 0.2, push: .zero, dt: 1.0 / 60, steps: 15)], limits: SIMD2(top, 0),
                ceiling: ceiling, uniforms: calm)[0].w
        }
        #expect(speeds[1] - knee > 2 * (speeds[0] - knee), "\(speeds)")
    }

    /// A quiet flock of 2048 with the director off and soft limits on, Force Scale `forces`,
    /// `configure` setting the rest of the panel, stepped `frames` frames with `adjust` on
    /// each frame's uniforms.
    static func flock(
        forces: Double, frames: Int, configure: (FlockRenderer) -> Void = { _ in },
        adjust: (inout FlockUniforms) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 2048)
        made.restingShapes.organic.isOn = false
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.softLimits] = 1
        made.tuning[.forceScale] = forces
        configure(made)
        try step(made, frames: frames, adjust: adjust)
        return made
    }

    /// Steps `made` `frames` quiet frames as the app steps it, `adjust` on each one's uniforms.
    static func step(
        _ made: FlockRenderer, frames: Int, adjust: (inout FlockUniforms) -> Void = { _ in }
    ) throws {
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                var uniforms = made.makeUniforms(
                    .untapped, dt: 1.0 / 60, headroom: 1, width: 64, height: 64)
                adjust(&uniforms)
                made.encodeStep(&uniforms, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
    }

    /// The bound's band (ADR 0346) acts whole whatever the force scale: a flock run fast by
    /// its lowest speed, which the force scale leaves alone, against a weak bound piles on the
    /// grid's guard with the hard wall, and with the band stays off it at Force Scale 0.05
    /// too. Measured 0.97 and 0; with the band under the force scale (`held -= banded` dropped
    /// in the steer kernel), 0.97 and 0.17, and it fails.
    @Test func theBandActsWholeWhateverTheForceScale() throws {
        func piled(band: Float) throws -> Float {
            let made = try Self.flock(forces: 0.05, frames: 240) {
                $0.tuning[.topSpeed] = 2
                $0.tuning[.lowestSpeed] = 1
                $0.tuning[.boundPull] = 1
            } adjust: {
                $0.body.w = band
            }
            return try CorpusPrevalence.guardShare(made)
        }
        let wall = try piled(band: 0)
        let band = try piled(band: 1)
        #expect(wall > 0.1, "with the wall \(wall) at the guard")
        #expect(band < 0.04, "with the band \(band) at the guard")
    }

    /// A shape's pull is not weakened by the force scale: the helix, settled at Force Scale 1,
    /// holds its particles about as near their places for two seconds at 0.1, against the
    /// lowest speed, which the force scale leaves alone. Fails with the formations' and
    /// shapes' pulls under the force scale (`formed` left in `scaled` in the steer kernel),
    /// which left a calm haze's banks no brighter than an even haze's. Measured 0.052 R and
    /// 0.044 R; with that, 0.052 R and 0.106 R.
    @Test func aShapesPullIsNotWeakenedByTheForceScale() throws {
        func off(forces: Double) throws -> Float {
            let made = try Self.flock(forces: 1, frames: 300) {
                $0.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
            }
            made.tuning[.forceScale] = forces
            try Self.step(made, frames: 120)
            let step = try #require(made.lastStep)
            return FlockShapeTests.offShape(try made.readPositions(), step) / step.shapeWeights.z
        }
        let whole = try off(forces: 1)
        let calm = try off(forces: 0.1)
        #expect(calm < 1.25 * whole, "\(calm) R against \(whole) R")
    }

    /// What reads a particle's speed for its light reads it over the flock's pace, the bulk's
    /// ceiling under the soft limits, so calm music, which lowers the pace, doesn't dim the
    /// flock: at half the pace a particle at half the top is lit as one at the top is at the
    /// whole pace, within 1% (measured 2.709 against 2.714: the palette reads the velocity
    /// too). Off, the top speed alone. Fails with the light's speed over the top speed alone
    /// (`u.motion.y` in `particleLight`): 1.693 against 2.714.
    @Test func theLightReadsTheSpeedOverThePace() throws {
        var orb = SwarmHarness.orb(at: SIMD3(0.3, 0, 0))
        orb.color = SIMD4(1, 0.5, 0.2, 1)
        let orbs = try harness.buffer([orb])
        func light(soft: Bool, pace: Float, speed: Float) throws -> Float {
            var u = uniforms()
            u.orbShape.z = 1
            u.motion.y = 0.45
            u.limits.y = soft ? 1 : 0
            u.softSpeed.y = pace
            let velocities = try harness.buffer([SIMD4<Float>(speed, 0, 0, 0)])
            let lit = try harness.vectors(1, kernel: "probeLight") { encoder, out in
                encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.setBuffer(orbs, offset: 0, index: 1)
                encoder.setBuffer(velocities, offset: 0, index: 2)
                encoder.setBuffer(out, offset: 0, index: 3)
            }[0]
            return lit.x + lit.y + lit.z
        }
        let calm = try light(soft: true, pace: 0.5, speed: 0.225)
        let whole = try light(soft: true, pace: 1, speed: 0.45)
        let off = try light(soft: false, pace: 0.5, speed: 0.225)
        #expect(calm > 0 && abs(calm - whole) < 0.01 * whole, "\(calm) against \(whole)")
        #expect(off < 0.8 * calm, "\(off) against \(calm)")
    }
}
