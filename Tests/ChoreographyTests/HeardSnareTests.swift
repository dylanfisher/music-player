import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The heard snare, which the snare's sweep follows (ADR 0296), on scripted steps at 60 fps.
@Suite(.largeStack) struct HeardSnareTests {
    static let dt: Float = 1.0 / 60
    static let snare = HeardKickTests.snare

    /// Each snare the tracker is sure of starts a sweep the other way from the last; a frame
    /// that reads the same hits again, and a snare under `DrumReading.heard`, start none.
    /// Fails if the sense no longer flips, or if the confidence is not checked.
    @Test func eachHeardSnareTurnsTheOtherWay() {
        var heard = HeardSnare()
        let first = heard.step(drums: Self.snare, dt: Self.dt)
        #expect(heard.step(drums: Self.snare, dt: Self.dt) == nil)
        for _ in 0..<20 { #expect(heard.step(drums: .none, dt: Self.dt) == nil) }
        var unsure = Self.snare
        unsure.snareConfidence = DrumReading.heard / 2
        #expect(heard.step(drums: unsure, dt: Self.dt) == nil)
        let second = heard.step(drums: Self.snare, dt: Self.dt)
        #expect(first.map(abs) == 1 && second == first.map { -$0 })
    }

    /// Hats every seven frames, near nine a second, start a sparkle no more often than
    /// `HeardHat.gapSeconds` apart, each of the same size, and a director that has heard hard
    /// music for a minute and a half lights them whole, where a fresh one, its track not hard,
    /// lights them at `HeardHat.softShare` (ADR 0403). Mutations: the tracker's own wait as the
    /// gap sparkles on every hat; the light left unscaled by hardness lights both whole.
    @Test func theDirectorsSparklesAreSpacedAndFollowTheHardness() {
        let hat = DrumReading(
            kick: 0, snare: 0, hat: 0.8, kickConfidence: 0, snareConfidence: 0,
            hatConfidence: 0.7)
        func sparkles(_ director: Director) -> [SIMD2<Float>] {
            var director = director
            var direction = Direction(base: TuningValues())
            direction.kick = 0.8
            var sizes: [SIMD2<Float>] = []
            for frame in 0..<120 {
                // Each hat read on two frames.
                let drums = frame % 7 < 2 ? hat : .none
                director.stepDrumWaves(
                    &direction, kickFires: false, features: HeardKickTests.features(drums),
                    beat: 0.5, dt: Self.dt, base: TuningValues())
                if direction.hatSparkle > 0 {
                    sizes.append(SIMD2(direction.hatSparkle, direction.hatSparkleLight))
                }
            }
            return sizes
        }
        var hard = Director()
        for index in 0..<(90 * 60) {
            _ = hard.step(
                features: DirectorTests.hard(Double(index) / 60), occupancy: nil,
                dt: Self.dt, base: TuningValues())
        }
        let soft = sparkles(Director())
        let loud = sparkles(hard)
        // Two seconds: a sparkle every 28 frames, the first hat after each gap of 0.4 s.
        #expect(soft.count == 5 && loud.count == 5, "\(soft.count) and \(loud.count)")
        let whole = 0.8 * Float(Tune.hatSparkle.defaultValue)
        #expect(soft.allSatisfy { abs($0.x - whole) < 1e-6 }, "\(soft)")
        #expect(loud.allSatisfy { abs($0.x - whole) < 1e-6 }, "\(loud)")
        #expect(loud.allSatisfy { $0.y > 0.98 }, "\(loud)")
        #expect(soft.allSatisfy { abs($0.y - HeardHat.softShare) < 0.02 }, "\(soft)")
    }

    /// The director's sweep is the heard snare's sense times Snare Twist and its kick, and none
    /// on a kick alone, or within `CameraCuts.afterBurstBeats` of a burst (rule 8). Fails if
    /// `stepDrumWaves` leaves the burst's hold off the sweep, or reads a kick as a snare.
    @Test func theDirectorsTwistFollowsTheSnareAndStandsDownForABurst() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        direction.kick = 0.8
        func step(_ drums: DrumReading, burst: Float = 0) -> Float {
            direction.burst = burst
            director.stepDrumWaves(
                &direction, kickFires: false, features: HeardKickTests.features(drums),
                beat: 0.5, dt: Self.dt, base: TuningValues())
            return direction.snareTwist
        }
        let twist = step(Self.snare)
        #expect(abs(abs(twist) - 0.8 * Float(Tune.snareTwist.defaultValue)) < 1e-6, "\(twist)")
        for _ in 0..<20 { #expect(step(.none) == 0) }
        #expect(step(HeardKickTests.kick) == 0)
        for _ in 0..<20 { _ = step(.none) }
        #expect(step(Self.snare, burst: 1) == 0)
    }
}
