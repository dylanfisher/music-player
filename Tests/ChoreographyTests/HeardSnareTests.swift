import Testing

@testable import Analysis
@testable import Choreography

/// The heard snare, which the snare's twist follows (ADR 0296), on scripted steps at 60 fps.
@Suite struct HeardSnareTests {
    static let dt: Float = 1.0 / 60
    static let snare = HeardKickTests.snare

    /// Each snare the tracker is sure of starts a twist the other way from the last; a frame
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

    /// The director's twist is the heard snare's sense times Snare Twist and its kick, and none
    /// on a kick alone, or within `CameraCuts.afterBurstBeats` of a burst (rule 8). Fails if
    /// `stepDrumWaves` leaves the burst's hold off the twist, or reads a kick as a snare.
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
