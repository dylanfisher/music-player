import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A slow body under fast accents (plan item 29): Slow Body gives music that isn't calm a
/// share of calm music's slow body, and leaves its accents at their own pace.
@Suite(.largeStack) struct BodyPaceTests {
    static let fps = 60.0

    /// Medium music at 122 BPM: a kick on every beat, a snare on two and four, hats on the
    /// eighths, about seven onsets a second, the level near 0.65 and the low bands near 0.5;
    /// busy, so not calm, and too quiet to be hard.
    static func medium(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 122
        func pulse(every period: Double, offset: Double = 0) -> Float {
            let since = (seconds - offset).truncatingRemainder(dividingBy: period)
            return since < 0 ? 0 : Float(exp(-since / 0.12))
        }
        let kick = pulse(every: beat)
        var bands = SIMD16<Float>(repeating: 0.55 + 0.05 * pulse(every: beat / 2))
        for band in Orbs.lowBands { bands[band] = 0.45 + 0.1 * kick }
        return LiveFeatures(
            bands: bands, level: 0.63 + 0.04 * kick,
            onsets: SIMD3(
                kick, pulse(every: 2 * beat, offset: beat), pulse(every: beat / 2, offset: beat / 4)
            ),
            isTapped: true)
    }

    struct Run {
        var directions: [Direction] = []
        var director: Director
        /// The length of each ordinary camera move started, outside a run of cuts.
        var moves: [Float] = []
        /// Each frame's share of the slow body, by the part of the track (`BodyWhen`).
        var shares: [Float] = []
    }

    /// The directions a director seeded `seed` gives over `seconds` of `source` at `base`.
    static func run(
        seconds: Double, seed: UInt32 = 1, base: TuningValues,
        source: (Double) -> LiveFeatures
    ) -> Run {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        var shaping = AudioShaping()
        var run = Run(director: director)
        var last: CameraCuts.Tween?
        for index in 0..<Int(seconds * fps) {
            let features = shaping.features(
                live: source(Double(index) / fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            run.directions.append(
                director.step(features: features, occupancy: nil, dt: Float(1 / fps), base: base))
            let cuts = director.cuts
            if let tween = cuts.tween, tween != last, cuts.activeSequence == nil,
                tween.elapsed <= Float(1 / fps)
            {
                run.moves.append(tween.duration)
            }
            last = cuts.tween
            run.shares.append(BodyPace(base, director.shown, director.bodyWhen.share).share)
        }
        run.director = director
        return run
    }

    static func tuned(_ lever: Float, accents: Float = 0.5) -> TuningValues {
        var base = TuningValues.trackOnly
        base[.slowBody] = Double(lever)
        base[.accentLift] = Double(accents)
        return base
    }

    /// At Slow Body 0 the lever is the identity: on medium, hard and calm music as the
    /// director shows it after each run, and across the character's whole range, the share is
    /// exactly 0, every factor exactly 1, and the body's pace exactly the drift's, so each
    /// value it multiplies is the old one, bit for bit.
    @Test func atZeroTheLeverIsTheIdentity() {
        let base = Self.tuned(0)
        var shown = [Self.medium, DirectorTests.hard, DirectorTests.ambient].map {
            Self.run(seconds: 20, base: base, source: $0).director
        }.map { ($0.shown, $0.character, $0.ambience.frame) }
        #expect(shown.map(\.0.calm).max()! > 0.6 && shown.map(\.0.hardness).max()! > 0.6)
        for calm in stride(from: Float(0), through: 1, by: 0.05) {
            for hardness in stride(from: Float(0), through: 1, by: 0.05) {
                var traits = shown[0].0
                (traits.calm, traits.hardness) = (calm, hardness)
                shown.append((traits, shown[0].1, shown[0].2))
            }
        }
        for (traits, character, frame) in shown {
            let body = BodyPace(base, traits, 1)
            // Slice 3: whatever share the part takes, and Accent Lift lifts nothing.
            for section in [0, 0.5, 1, BodyWhen.breakdownTakes] {
                #expect(BodyPace(base, traits, section) == body, "\(traits) \(section)")
                for accents in [Float(0.5), 1] {
                    var lifted = base
                    lifted[.accentLift] = Double(accents)
                    let lift = AccentLift(lifted, traits, section)
                    #expect(lift.lift == 0 && lift.factors.allSatisfy { $0 == 1 }, "\(traits)")
                }
            }
            #expect(body.share == 0 && body.motion == 1 && body.lengthens == 1, "\(traits)")
            let paces = body.paces(character, frame)
            #expect(paces.body.bitPattern == paces.drift.bitPattern, "\(traits)")
            #expect(paces.drift.bitPattern == (character.paceScale * frame.pace).bitPattern)
            // Slice 2: the calm the body behaves as is the music's own, so the swarm takes
            // none of the calm's physics and the swimmers' draw softens the drums as before.
            #expect(body.calm.bitPattern == traits.calm.bitPattern, "\(traits)")
            #expect(paces.calm.bitPattern == traits.calm.bitPattern, "\(traits)")
            let moment = SwarmPhysics.Moment(
                isBreakdown: false, build: 0, calm: traits.calm, isIdle: false, beatSeconds: 0.5,
                dt: 1 / 60, hardness: traits.hardness, carried: body.calm)
            #expect(SwarmPhysics.carried(moment) == 0, "\(traits)")
            let main = SwarmPhysics.Mood.main.target
            #expect(main.toward(.calm, SwarmPhysics.carried(moment)) == main)
            let quiet = Swimmers.quiet(calm: traits.calm, pace: traits.pace)
            for seed in UInt32(1)...4 {
                var (old, new) = (SeededRandom(seed: seed), SeededRandom(seed: seed))
                let chance = Swimmers.chance(quiet: quiet, driving: 0.3)
                let before = Swimmers.draw(&old, quiet: quiet, driving: 0.3)
                #expect(before == Swimmers.draw(&new, quiet: quiet, driving: 0.3, own: chance))
            }
        }
    }

    /// Slice 2, a smoke test: 40 s of medium music at Slow Body 0.75 gives no value that isn't
    /// finite, carries calm's behaviours into the body (the haze's steer, the slow trails'
    /// level, the slime's memory and the speed's spread above their means at 0), and leaves the
    /// kick no smaller, frame by frame.
    @Test func calmsBehavioursComeIntoMediumMusic() {
        let still = Self.run(seconds: 40, base: Self.tuned(0), source: Self.medium).directions
        let slow = Self.run(seconds: 40, base: Self.tuned(0.75), source: Self.medium).directions
        let settled = Int(10 * Self.fps)..<still.count
        func mean(_ run: [Direction], _ value: (Direction) -> Float) -> Float {
            settled.map { value(run[$0]) }.reduce(0, +) / Float(settled.count)
        }
        let lanes: [(String, (Direction) -> Float)] = [
            ("steer", { $0.ambience.steer }), ("trail", { $0.ambience.trailLevel }),
            ("slime", { $0.swarm.slimeSeconds }), ("spread", { $0.speedSpread }),
        ]
        for (name, value) in lanes {
            #expect(mean(slow, value) > mean(still, value), "\(name)")
        }
        for direction in slow {
            let values = [
                direction.topSpeed, direction.spread, direction.flowSpeed, direction.kick,
                direction.swarm.noise, direction.ambience.steer, direction.ambience.trail,
                direction.speedSpread, direction.swimmers.share, direction.shapeParams.w,
            ]
            #expect(values.allSatisfy { $0.isFinite })
        }
        #expect(zip(still, slow).allSatisfy { $1.kick >= $0.kick })
        #expect(mean(slow, \.kick) > 0.1)
    }

    /// What the tests below read of a run.
    struct Measured: Sendable {
        /// Each frame's flow, orbs' spin, orbit, path, force scale and top speed, and its
        /// kick, kick wave and shock.
        var body: [[Float]]
        var accents: [[Float]]
        var hueTurns: Float
        var moves: [Float]

        init(_ run: Run) {
            body = run.directions.map {
                [$0.flowSpeed, $0.orbSpin, $0.orbitSpeed, $0.pathSpeed, $0.forceScale, $0.topSpeed]
            }
            accents = run.directions.map { [$0.kick, $0.kickWave, $0.shock] }
            hueTurns = run.director.hueTurns
            moves = run.moves
        }
    }

    /// 40 s of medium music at Slow Body 0.75, the value for the owner to try, and Accent
    /// Lift 0: the body slower than at 0 (the flow, the orbs' spin, the orbit and the path at
    /// 0.55 of their pace, the force scale and the top speed lower), and the kick, its wave,
    /// the shocks and the hue's turning those at 0, frame by frame.
    @Test func theBodySlowsAndTheAccentsKeepTheirPace() {
        let still = Measured(Self.run(seconds: 40, base: Self.tuned(0), source: Self.medium))
        let slow = Measured(
            Self.run(seconds: 40, base: Self.tuned(0.75, accents: 0), source: Self.medium))
        let settled = Int(10 * Self.fps)..<still.body.count
        func mean(_ run: Measured, _ lane: Int) -> Float {
            settled.map { run.body[$0][lane] }.reduce(0, +) / Float(settled.count)
        }
        for (lane, name) in ["flow", "spin", "orbit", "path"].enumerated() {
            let ratio = mean(slow, lane) / mean(still, lane)
            #expect(ratio > 0.45 && ratio < 0.65, "\(name): \(ratio)")
        }
        #expect(mean(slow, 4) < 0.85 * mean(still, 4))
        #expect(mean(slow, 5) < mean(still, 5))
        #expect(still.accents == slow.accents)
        #expect(still.accents.contains { $0[1] > 0 } && still.accents.contains { $0[2] > 0 })
        #expect(still.hueTurns == slow.hueTurns)
    }

    /// Accent Lift at 0 is the identity whatever Slow Body is: on medium, hard and calm music,
    /// in any part, every factor is exactly 1 and a frame's direction is left as it was.
    @Test func accentLiftAtZeroIsTheIdentity() {
        let base = Self.tuned(0.75, accents: 0)
        for source in [Self.medium, DirectorTests.hard, DirectorTests.ambient] {
            let run = Self.run(seconds: 12, base: Self.tuned(0.75), source: source)
            for section in [0, 0.5, 1, BodyWhen.breakdownTakes] {
                let lift = AccentLift(base, run.director.shown, section)
                #expect(lift.lift == 0 && lift.factors.allSatisfy { $0 == 1 })
                for direction in run.directions.suffix(120) {
                    var lifted = direction
                    lift.apply(to: &lifted)
                    #expect(lifted == direction)
                }
            }
        }
    }

    /// A smoke test of Accent Lift and of when the body is slow: 40 s of medium music at Slow
    /// Body 0.75 and Accent Lift 0.5 give finite values, a larger kick and hit light than at
    /// Accent Lift 0 and the body's share over the track; and on hard music with live drops
    /// the share is all but gone a beat after each drop's burst.
    @Test func theAccentsCarryThePaceAndADropHitsWhole() {
        let flat = Self.run(seconds: 40, base: Self.tuned(0.75, accents: 0), source: Self.medium)
        let lifted = Self.run(seconds: 40, base: Self.tuned(0.75), source: Self.medium)
        let settled = Int(10 * Self.fps)..<flat.directions.count
        func mean(_ run: Run, _ value: (Direction) -> Float) -> Float {
            settled.map { value(run.directions[$0]) }.reduce(0, +) / Float(settled.count)
        }
        for direction in lifted.directions {
            let values = [
                direction.kick, direction.hatSparkle, direction.orchestrated.hitLight,
                direction.orchestrated.kickWavePush, direction.orchestrated.heatColor,
                direction.orchestrated.burstKick, direction.color.accents.sum(),
            ]
            #expect(values.allSatisfy { $0.isFinite })
        }
        #expect(mean(lifted, \.kick) > 1.1 * mean(flat, \.kick))
        #expect(mean(lifted, \.orchestrated.hitLight) > mean(flat, \.orchestrated.hitLight))
        #expect(mean(lifted, \.orchestrated.hitLight) < 1.15 * mean(flat, \.orchestrated.hitLight))
        #expect(lifted.shares[settled].allSatisfy { $0 > 0.4 && $0 <= 1 })

        let drops = Self.run(seconds: 60, base: Self.tuned(0.75)) {
            DirectorTests.hardWithDrops($0, cycle: 37)
        }
        let beat = Int((60.0 / 138 * Self.fps).rounded(.up))
        let hits = drops.directions.indices.filter { drops.directions[$0].event == .burst(.drop) }
        #expect(!hits.isEmpty)
        for hit in hits where hit + beat < drops.shares.count {
            #expect(drops.shares[hit + beat] < 0.05, "\(hit)")
        }
        #expect(drops.shares[..<Int(20 * Self.fps)].contains { $0 > 0.2 })
    }
}
