import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Trails on a few particles only (ADR 0434): the share of the flock that are tracers, from the
/// panel's Tracers and the track's pace, as the director directs it.
@Suite(.largeStack) struct TracersTests {
    static let fps = 30.0
    /// A run of the director here takes a few seconds alone; this is its ceiling, timed in the
    /// test's body, since a `timeLimit` counts the wait for `.largeStack`'s gate too.
    static let ceiling = Duration.seconds(60)

    /// At the lever's 1 every particle is a tracer on any music, so the streaks are drawn as
    /// before; at 0 none is, and a lever past the panel's range is held to it. Mutation:
    /// without the clamp and the early 1, a lever of 1.5 gives a share past 1.
    @Test func theLeversEndsAreEveryParticleAndNone() {
        for pace: Float in [0, 0.3, 0.8, 1] {
            #expect(Tracers.share(lever: 1, pace: pace) == 1)
            #expect(Tracers.share(lever: 1.5, pace: pace) == 1)
            #expect(Tracers.share(lever: 0, pace: pace) == 0)
        }
    }

    /// At the panel's default the share is a few percent at most, on the slowest music, and
    /// falls as the pace rises: the fastest music has at most two thirds of the slowest's.
    /// Mutation: `paceSteeper` 0 gives every pace the same share.
    @Test func fasterMusicHasFewerTracers() {
        let lever = Float(TuningValues()[.tracers])
        let shares = stride(from: Float(0), through: 1, by: 0.1).map {
            Tracers.share(lever: lever, pace: $0)
        }
        #expect(shares[0] <= 0.05, "\(shares[0]) of the flock on the slowest music")
        #expect(shares[0] > 0)
        for (slower, faster) in zip(shares, shares.dropFirst()) { #expect(faster < slower) }
        #expect(shares.last! <= 2 * shares[0] / 3, "\(shares)")
    }

    /// The director gives the share each frame from the panel's lever and the pace it shows,
    /// and the panel's row reads it: on a hard track, whose pace is past 0.2, under the lever;
    /// a lever of 1 at 1 there too.
    /// Mutation: not setting `direction.tracers` in the director's step leaves it at the lever.
    @Test func theDirectorGivesTheShareByThePace() {
        func run(lever: Double) -> (Direction, Float) {
            var director = Director(seed: 7)
            var shaping = AudioShaping()
            var base = TuningValues()
            base[.tracers] = lever
            // A track may draw a reading to move the share (ADR 0587).
            base[.drawnWiring] = 0
            let dt = 1 / Self.fps
            var direction: Direction?
            for index in 1...Int(30 * Self.fps) {
                let features = shaping.features(
                    live: DirectorTests.hard(Double(index) * dt), mode: .live,
                    smoothingSeconds: 0.3, dt: dt)
                direction = director.step(
                    features: features, occupancy: nil, dt: Float(dt), base: base)
            }
            return (direction!, director.shown.pace)
        }
        let took = ContinuousClock().measure {
            let lever = TuningValues()[.tracers]
            let (direction, pace) = run(lever: lever)
            #expect(pace > 0.2, "the hard music's pace \(pace)")
            let share = Tracers.share(lever: Float(lever), pace: pace)
            #expect(direction.tracers == share)
            #expect(direction.value(of: .tracers) == share)
            #expect(share < Float(lever))
            #expect(run(lever: 1).0.tracers == 1)
        }
        #expect(took < Self.ceiling, "took \(took)")
    }
}
