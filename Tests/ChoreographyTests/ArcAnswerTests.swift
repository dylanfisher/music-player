import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The track's arc, dissonance, chord changes and loudness range leaning the director's own
/// decisions (`ArcAnswer`, ADR 0476), on generated maps.
@Suite(.largeStack) struct ArcAnswerTests {
    /// A 90 s track, quiet to 30 s and loud after, with a deep map whose arc is `arc`, sure,
    /// peaking at `peak` seconds, and whose harmony is rough and moving.
    static func map(_ arc: DeepMap.Arc, peak: Double = 45) -> SongMap {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 90,
                [
                    SongPlanTests.Part(start: 0, kind: .intro, intensity: 0.3),
                    SongPlanTests.Part(start: 30, kind: .main, intensity: 0.9),
                ]))
        map.deep?.arc = arc
        map.deep?.arcConfidence = 1
        map.deep?.peakSeconds = peak
        map.deep?.dissonance = Data(repeating: 120, count: 90)
        map.deep?.chordChangesPerBar = 3
        map.deep?.chordConfidence = 1
        map.deep?.loudnessRangeDB = 14
        return map
    }

    /// The director's frames over the 90 s of `map` at Arc Answer `lever`.
    static func frames(_ map: SongMap, lever: Double) -> [DirectorTests.Frame] {
        var base = TuningValues()
        base[.arcAnswer] = lever
        return DirectorTests.run(
            seconds: 90, base: base, director: Director(seed: 5), map: map,
            source: DirectorTests.hard)
    }

    /// A ramp opens the drifted ranges' top late, an arch near its peak's time, and an even
    /// track not at all.
    @Test func theArcOpensTheTopWhereItPeaks() {
        let ramp = Self.map(.ramp)
        #expect(ArcAnswer.top(ramp, at: 10) == ArcAnswer.heldTop)
        #expect(ArcAnswer.top(ramp, at: 85) > 0.999)
        let arch = Self.map(.arch, peak: 60)
        let tops = stride(from: 0.0, through: 90, by: 1).map { ($0, ArcAnswer.top(arch, at: $0)) }
        let highest = tops.max { $0.1 < $1.1 }!
        #expect(abs(highest.0 - 60) <= 5 && highest.1 > 0.999)
        #expect(tops.first!.1 < 0.6 && ArcAnswer.top(arch, at: 20) < ArcAnswer.top(arch, at: 50))
        #expect(ArcAnswer.top(Self.map(.plateau), at: 10) == 1)
    }

    /// A ramp holds the drifted values under their tops in its first third, and lets them
    /// back by its last; at Arc Answer 0 the readings change nothing.
    @Test func aRampHoldsTheTopBackUntilLate() {
        let held = Self.frames(Self.map(.ramp), lever: 1)
        let off = Self.frames(Self.map(.ramp), lever: 0)
        let plain = Self.frames(Self.map(.other), lever: 0)
        /// The mean of the orchestrated values over the frames from `from` to `to` seconds, as
        /// a share of each one's range, held less free.
        func gap(_ from: Double, _ to: Double) -> Float {
            let window = held.indices.filter { (from..<to).contains(held[$0].time) }
            var sum: Float = 0
            for index in window {
                for spec in ParameterOrchestrator.specs {
                    let span = Float(spec.tune.range.upperBound - spec.tune.range.lowerBound)
                    sum +=
                        (held[index].direction.value(of: spec.tune)!
                            - off[index].direction.value(of: spec.tune)!) / span
                }
            }
            return sum / Float(window.count * ParameterOrchestrator.specs.count)
        }
        let (first, last) = (gap(10, 30), gap(75, 90))
        #expect(first < -0.005 && abs(last) < abs(first) / 3, "\(first) \(last)")
        #expect(held.contains { $0.direction.arcShare > 0.5 })
        #expect(
            zip(off, plain).allSatisfy {
                PartTraitsTests.text(of: $0.direction) == PartTraitsTests.text(of: $1.direction)
            })
    }

    /// A dissonant track's cast takes more of the rough formations and palettes than a
    /// consonant one's, from the same seeds; at no roughness it is the cast as before.
    @Test func dissonanceLeansTheCastRough() {
        let traits = TrackCharacter.Traits(hardness: 0.7, pace: 0.6, drops: 0.5, calm: 0.1)
        func roughMembers(_ rough: Float) -> Int {
            (0..<64).reduce(0) { count, seed in
                let cast = TrackCast(
                    seed: UInt32(seed), traits: traits, source: .deepMap, rough: rough)
                let members =
                    cast.formations.map(ArcAnswer.edge)
                    + [cast.home, cast.contrast].map(ArcAnswer.edge)
                return count + members.filter { $0 > 0 }.count
            }
        }
        #expect(roughMembers(1) > roughMembers(-1) + 16)
        #expect(
            TrackCast(seed: 9, traits: traits, source: .deepMap, rough: 0)
                == TrackCast(seed: 9, traits: traits, source: .deepMap))
        #expect(ArcAnswer.roughness(Self.map(.other).deep) > 0.9)
    }

    /// Moving harmony changes the palette more often than static harmony: its color's hold,
    /// the run of changes on one palette, is shorter.
    @Test func movingChordsShortenTheColorsHold() {
        let traits = TrackCharacter.Traits(hardness: 0.5, pace: 0.5, drops: 0.5, calm: 0.2)
        func hold(_ harmony: Float) -> Float {
            let cast = TrackCast(seed: 3, traits: traits, source: .deepMap, harmony: harmony)
            var random = SeededRandom(seed: 11)
            let picks = (0..<400).map { _ in
                cast.palette(burst: false, massed: false, random: &random)
            }
            let runs = 1 + zip(picks, picks.dropFirst()).filter { $0 != $1 }.count
            return Float(picks.count) / Float(runs)
        }
        #expect(hold(1) < hold(0) && hold(0) < hold(-1))
        #expect(ArcAnswer.motion(Self.map(.other).deep) > 0.7)
        #expect(ArcAnswer.width(Self.map(.other).deep) > 0.7)
    }

    /// A wholly rough track's noise reaches the steer pass `roughNoise` higher, once, with Flock
    /// Order off, part way and whole. Mutation: the lean put on the panel's row instead, as it
    /// was, is lost at Flock Order 1 and fails.
    @Test func theRoughnessReachesTheSteerPassOnce() {
        let plan = SongPlan(map: Self.map(.other), families: [], phraseBeats: 16)
        func noise(arc: Double, order: Double) -> Float {
            var base = TuningValues()
            base[.arcAnswer] = arc
            base[.flockOrder] = order
            var answer = ArcAnswer()
            let leant = answer.step(base, plan: plan, at: 40, dt: 1000)
            var direction = Direction(base: leant)
            direction.swarm = SwarmPhysics.Mood.main.target
            direction.setSwarmValues(base: leant, speciesAllowed: true)
            answer.apply(to: &direction)
            return FlockOrder.lifted(
                alignment: base.float(.alignment), multiplier: direction.swarm.alignment,
                noise: direction.swarmJitter, share: direction.swarm.noise,
                lever: base.float(.flockOrder), particles: 2_000_000,
                flow: base.float(.flowStrength)
            ).noise
        }
        for order in [0, 0.5, 1] {
            let gain = noise(arc: 1, order: order) / noise(arc: 0, order: order)
            #expect(abs(gain - 1 - ArcAnswer.roughNoise) < 0.01, "Flock Order \(order): \(gain)")
        }
    }
}
