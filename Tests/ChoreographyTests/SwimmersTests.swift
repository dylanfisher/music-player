import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The swimmers as the director directs them (ADR 0433): drawn with each look and only then,
/// likelier and larger on calm music, eased in and out with no step.
@Suite(.largeStack) struct SwimmersTests {
    static let fps = 30.0
    /// A run of the director here takes a few seconds alone; this is its ceiling, timed in the
    /// test's body, since a `timeLimit` counts the wait for `.largeStack`'s gate too.
    static let ceiling = Duration.seconds(60)

    static func timed<T>(_ body: () -> T) -> T {
        var result: T?
        let took = ContinuousClock().measure { result = body() }
        #expect(took < ceiling, "took \(took)")
        return result!
    }

    /// What a director run saw at each step: the look's count of changes, the draw and the
    /// frame.
    struct Step {
        var changes: Int
        var draw: Swimmers.Draw
        var frame: Swimmers.Frame
        var kick: Float
    }

    static func run(
        _ source: (Double) -> LiveFeatures, seconds: Double = 150, seed: UInt32 = 5,
        lever: Double = 1
    ) -> [Step] {
        var director = Director(seed: seed)
        var shaping = AudioShaping()
        var base = TuningValues()
        base[.swimmers] = lever
        let dt = 1 / fps
        var steps: [Step] = []
        for index in 1...Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(dt), base: base)
            steps.append(
                Step(
                    changes: director.looks.changes, draw: director.heardSnare.swimmers.draw,
                    frame: direction.swimmers, kick: direction.kick))
        }
        return steps
    }

    /// On calm music and on hard music, the draw (the share, the drums' scale, the shoot-offs)
    /// moves only on a step where the look's count of changes moved, and the draw does move.
    /// Mutation: a draw on every kick (`hit` drawing again) moves it with no change of look.
    @Test func theDrawChangesOnlyWithTheLook() {
        for source in [DirectorTests.ambient, DirectorTests.hard] {
            let steps = Self.timed { Self.run(source) }
            var draws: Set<String> = []
            for (before, after) in zip(steps, steps.dropFirst()) where after.draw != before.draw {
                #expect(after.changes != before.changes, "the draw moved with no change of look")
            }
            for step in steps { draws.insert("\(step.draw)") }
            #expect(draws.count >= 2, "\(draws.count) draws over \(steps.last!.changes) looks")
        }
    }

    /// Over 2,000 seeds' draws at the music each of a calm and a hard run reads, the calm
    /// music's looks have swimmers at least twice as often as the hard music's and release a
    /// larger share; the hard music's are rare, a tenth of looks or fewer, and small; only the
    /// calm music's include a look of swimmers only. Each share is 0.1 to 0.4 or 1, and each
    /// drums' scale 0.3 to 0.7. Mutation: the chance not falling with the drive
    /// (`drivenKeeps` 1) puts the hard music's over a tenth.
    @Test func calmMusicHasSwimmersMoreOftenThanHardMusic() {
        func draws(_ source: (Double) -> LiveFeatures) -> [Swimmers.Draw] {
            var director = Director()
            var shaping = AudioShaping()
            let dt = 1 / Self.fps
            var made: [Swimmers.Draw] = []
            for index in 1...Int(90 * Self.fps) {
                let features = shaping.features(
                    live: source(Double(index) * dt), mode: .live, smoothingSeconds: 0.3, dt: dt)
                _ = director.step(
                    features: features, occupancy: nil, dt: Float(dt), base: TuningValues())
                guard index % Int(30 * Self.fps) == 0 else { continue }
                let quiet = Swimmers.quiet(calm: director.shown.calm, pace: director.shown.pace)
                let driving = PulsePeriod.driving(
                    hardness: director.shown.hardness, calm: director.shown.calm,
                    drive: director.drive)
                for seed in UInt32(1)...700 {
                    var random = SeededRandom(seed: seed &* 2_654_435_761)
                    made.append(Swimmers.draw(&random, quiet: quiet, driving: driving))
                }
            }
            return made
        }
        let calm = Self.timed { draws(DirectorTests.ambient) }
        let hard = Self.timed { draws(DirectorTests.hard) }
        func chance(_ all: [Swimmers.Draw]) -> Float {
            Float(all.filter { $0.share > 0 }.count) / Float(all.count)
        }
        func meanShare(_ all: [Swimmers.Draw]) -> Float {
            let some = all.filter { $0.share > 0 && $0.share < 1 }
            return some.reduce(0) { $0 + $1.share } / Float(max(some.count, 1))
        }
        #expect(chance(calm) >= 2 * chance(hard), "calm \(chance(calm)), hard \(chance(hard))")
        #expect(chance(hard) <= 0.1, "hard music has swimmers on \(chance(hard)) of looks")
        #expect(
            meanShare(calm) > meanShare(hard) + 0.05,
            "the share: calm \(meanShare(calm)), hard \(meanShare(hard))")
        #expect(calm.contains { $0.share == 1 }, "no calm look of swimmers only")
        #expect(!hard.contains { $0.share == 1 }, "a hard look of swimmers only")
        for draw in calm + hard where draw.share > 0 {
            #expect(draw.share == 1 || Swimmers.shares.contains(draw.share))
            #expect(Swimmers.drumScales.contains(draw.drums))
        }
    }

    /// The share shown eases from where it was to the draw's over one or two bars: no step
    /// moves it by more than a smoothstep over the shortest ease could, on calm music where
    /// swimmers come and go; the drums' scale on the direction's kick follows the share in.
    /// With Swimmers at 0 the share stays 0, the drums' scale 1 and no shoot-off starts.
    /// Mutations: the share set to the draw's at the change (no ease) makes a step of the whole
    /// share; the drums' scale not taking the lever moves it off 1.
    @Test func theShareEasesWithNoStep() {
        let steps = Self.timed { Self.run(DirectorTests.ambient, seconds: 300, seed: 11) }
        let dt = Float(1 / Self.fps)
        // A smoothstep over one bar at the fastest clock the director keeps, 200 BPM, moves at
        // most 1.5 of its rise a bar.
        let most = 1.5 * dt / (4 * 60 / 200)
        var largest: Float = 0
        for (before, after) in zip(steps, steps.dropFirst()) {
            largest = max(largest, abs(after.frame.share - before.frame.share))
        }
        #expect(steps.contains { $0.frame.share > 0.05 }, "no swimmers in 300 s of calm music")
        #expect(largest <= most, "the share moved \(largest) in a step, at most \(most)")
        let off = Self.timed { Self.run(DirectorTests.ambient, seconds: 300, seed: 11, lever: 0) }
        #expect(off.allSatisfy { $0.frame.share == 0 && $0.frame.drums == 1 })
        #expect(off.allSatisfy { $0.frame.shoot == 0 })
    }

    /// The released particles are a share of the particles by their own number, the same ones
    /// all through a look: the share at a step picks the identities whose hash is under it,
    /// so a larger share holds every particle a smaller one did. Stated here for the shader's
    /// pick (`Swimmers.released`), which the steer pass computes the same way.
    @Test func theReleasedAreStableByParticleNumber() {
        let identities = 0..<UInt32(20_000)
        let small = Set(identities.filter { Swimmers.released($0, share: 0.15) })
        let large = Set(identities.filter { Swimmers.released($0, share: 0.4) })
        #expect(small.isSubset(of: large))
        #expect(abs(Float(small.count) / 20_000 - 0.15) < 0.01, "\(small.count) at 0.15")
        #expect(abs(Float(large.count) / 20_000 - 0.4) < 0.01, "\(large.count) at 0.4")
        let again = Set(identities.filter { Swimmers.released($0, share: 0.15) })
        #expect(again == small)
    }

    /// A shoot-off comes only with a kick or a snare heard while swimmers are out, at the
    /// look's chance, and is the look's size times the hit's: on a pinned look with a chance
    /// of 1 every hit shoots, with 0 none does. Mutation: `hit` ignoring the chance.
    @Test func aShootOffFollowsTheLooksChance() {
        func shoots(chance: Float) -> Int {
            var swimmers = Swimmers()
            swimmers.pinned = Swimmers.Draw(
                share: 0.3, drums: 0.5, shootChance: chance, shootSize: 0.8, shootShare: 0.3)
            let moment = Swimmers.Moment(
                changes: 1, seed: 3, calm: 1, pace: 0, hardness: 0, drive: 0, beat: 0.5,
                lever: 1)
            var count = 0
            for _ in 0..<600 {
                swimmers.step(moment, dt: 1.0 / 60)
                swimmers.hit(size: 1)
                if swimmers.frame.shoot > 0 {
                    count += 1
                    #expect(abs(swimmers.frame.shoot - 0.8) < 1e-6)
                }
            }
            return count
        }
        #expect(shoots(chance: 1) > 500)
        #expect(shoots(chance: 0) == 0)
    }
}
