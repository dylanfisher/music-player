import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The flock's transition, Flock Order and the director's Local Order (ADR 0469).
@Suite(.largeStack) struct FlockOrderTests {
    /// The table gives its measured points, and between them rises with the alignment, the
    /// count and the flow, held at its ends and falling to 0 under the least alignment.
    @Test func theTableGivesItsPointsAndRisesBetweenThem() {
        let (low, high) = (FlockTransition.counts[0], FlockTransition.counts[1])
        let flow = FlockTransition.flows[1]
        for (index, alignment) in FlockTransition.alignments.enumerated() {
            let measured = FlockTransition.noise[0][0][index]
            #expect(
                abs(FlockTransition.noise(alignment: alignment, particles: low, flow: 0) - measured)
                    < 1e-5)
            #expect(
                abs(
                    FlockTransition.noise(alignment: alignment, particles: high, flow: flow)
                        - FlockTransition.noise[1][1][index]) < 1e-5)
        }
        let at = { (alignment: Float) in
            FlockTransition.noise(alignment: alignment, particles: 65_536, flow: flow / 2)
        }
        #expect(at(0) == 0 && at(1) < at(2) && at(4) < at(8) && at(12) < at(30))
        #expect(at(30) == at(60))
        #expect(
            FlockTransition.noise(alignment: 8, particles: low, flow: 0)
                < FlockTransition.noise(alignment: 8, particles: 100_000, flow: 0))
        #expect(
            FlockTransition.noise(alignment: 8, particles: high, flow: 0)
                == FlockTransition.noise(alignment: 8, particles: 2_000_000, flow: 0))
    }

    /// At 0 the lever gives back what it was given; at 1 the alignment is at least the
    /// lever's and the noise the transition's times the mood's share, held to the cap.
    @Test func theLeverRaisesTheAlignmentAndSetsTheNoiseAtTheEdge() {
        func lifted(_ lever: Float, share: Float = 1, noise: Float = 0.5) -> (Float, Float) {
            let lifted = FlockOrder.lifted(
                alignment: 0.09, multiplier: 1, noise: noise, share: share, lever: lever,
                particles: 32_768, flow: 0)
            return (lifted.alignment, lifted.noise)
        }
        #expect(lifted(0) == (0.09, 0.5))
        let edge = FlockTransition.noise(
            alignment: FlockOrder.alignment, particles: 32_768, flow: 0)
        #expect(lifted(1).0 == FlockOrder.alignment && abs(lifted(1).1 - edge) < 1e-6)
        #expect(abs(lifted(1, share: 0.15).1 - edge * FlockOrder.shares.lowerBound) < 1e-6)
        #expect(abs(lifted(1, share: 2.5).1 - edge * FlockOrder.shares.upperBound) < 1e-6)
        #expect(lifted(1, noise: 0).1 == 0)
        let half = lifted(0.5)
        #expect(half.0 > 0.09 && half.0 < FlockOrder.alignment && half.1 < 0.5 && half.1 > edge)
    }

    /// The mood sets Local Order: a build under 0, a breakdown and a calm part over 0, a drop
    /// near 0, eased, with the track's character widening each side; under Flock Order at 0
    /// the director gives the panel's.
    @Test func theMoodSetsLocalOrderUnderTheLever() {
        func settled(_ kind: SongSection.Kind, hardness: Float = 0, calm: Float = 0) -> Float {
            var physics = SwarmPhysics()
            var moment = SwarmPhysicsTests.moment(kind, calm: calm)
            moment.hardness = hardness
            return SwarmPhysicsTests.frames(&physics, moment, seconds: 10).last!.localOrder
        }
        #expect(settled(.build) < -0.9 && settled(.build, hardness: 1) < -1.9)
        #expect(settled(.breakdown) > 0.7 && settled(.intro, calm: 1) > 1.9)
        #expect(abs(settled(.drop)) < 0.05)
        var physics = SwarmPhysics()
        _ = SwarmPhysicsTests.frames(&physics, SwarmPhysicsTests.moment(.build), seconds: 10)
        let steps = SwarmPhysicsTests.frames(
            &physics, SwarmPhysicsTests.moment(.breakdown), seconds: 4
        ).map(\.localOrder)
        #expect(zip(steps, steps.dropFirst()).allSatisfy { abs($1 - $0) < 0.05 })
        #expect(FlockOrder.localOrder(panel: 0.4, directed: -1.5, lever: 0) == 0.4)
        #expect(FlockOrder.localOrder(panel: 0, directed: -1.5, lever: 1) == -1.5)
        var base = TuningValues()
        base[.localOrder] = 0.4
        base[.flockOrder] = 0
        var direction = Direction(base: base)
        direction.swarm.localOrder = -1.5
        direction.setSwarmValues(base: base, speciesAllowed: true)
        #expect(direction.value(of: .localOrder) == Float(base[.localOrder]))
        base[.flockOrder] = 1
        direction.setSwarmValues(base: base, speciesAllowed: true)
        #expect(direction.value(of: .localOrder) == -1.5)
    }
}

extension FlockOrderTests {
    /// How much of the noise the steer pass gets under Flock Order, against the transition's at
    /// its alignment, a part of `mood` keeps with `answer` on its direction.
    static func kept(
        _ mood: SwarmPhysics.Mood, _ answer: (inout Direction, TuningValues) -> Void
    ) -> Float {
        var base = TuningValues()
        base[.answerBudget] = 0
        var plain = Direction(base: base)
        plain.swarm = mood.target
        plain.setSwarmValues(base: base, speciesAllowed: true)
        var answered = plain
        answer(&answered, base)
        func share(_ direction: Direction) -> Float {
            let (count, flow) = (2_000_000, base.float(.flowStrength))
            let multiplier = direction.swarm.alignment
            let lifted = FlockOrder.lifted(
                alignment: base.float(.alignment), multiplier: multiplier,
                noise: direction.swarmJitter, share: direction.swarm.noise,
                lever: base.float(.flockOrder), particles: count, flow: flow)
            return lifted.noise
                / FlockTransition.noise(
                    alignment: lifted.alignment * multiplier, particles: count, flow: flow)
        }
        return share(answered) / share(plain)
    }

    /// In a main part a build's order, a stop's stillness and the quietest moment lower the
    /// noise the steer pass gets, and the drums' dropout raises it, as far as the answer asks or
    /// the cap on the mood's share lets it. Mutation: any of them scaling `swarmJitter` alone
    /// keeps the noise at 1 and fails.
    @Test func theAnswersNoiseReachesTheSteerPass() {
        var (stop, build, layers) = (DropLeadIn(), DropLeadIn(), LayerAnswers())
        (stop.stop, build.build, layers.drums) = (.init(1), .init(1), .init(1))
        let stopped = Self.kept(.main) { direction, _ in stop.apply(to: &direction, giveWay: 0) }
        let built = Self.kept(.main) { direction, _ in build.apply(to: &direction, giveWay: 0) }
        let out = Self.kept(.main) { direction, _ in layers.apply(to: &direction, giveWay: 0) }
        let quiet = Self.kept(.main) { direction, base in
            var director = DirectorPhraseTests.director(MomentAnswerTests.map, at: 4, base: base)
            director.stepMoments(
                &direction, at: MomentAnswerTests.quiet, base: base,
                beat: Float(MomentAnswerTests.beat))
        }
        let (least, most) = (FlockOrder.shares.lowerBound, FlockOrder.shares.upperBound)
        #expect(abs(built - least) < 1e-4 && abs(stopped - least) < 1e-4, "\(built) \(stopped)")
        #expect(abs(quiet - least) < 1e-4, "\(quiet)")
        #expect(abs(out - most) < 1e-4, "\(out)")
    }
}
