import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director's answer to a bass return (ADR 0437), on the hand-built maps of
/// `DirectorDropTests`: a return on the 22nd beat, a drop at 15 s.
@Suite(.largeStack) struct BassReturnAnswerTests {
    static let beat = SongPlanTests.beat
    static let back = 22 * beat
    static let drop = 15.0

    /// What happened at each frame of playing `map` from 6 s to 18 s at 20 frames a second:
    /// its time, the direction and the kick's floor after it.
    static func play(_ map: SongMap, base: TuningValues = TuningValues()) -> [(
        seconds: Double, direction: Direction, floor: Float
    )] {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: 6)
        return (1...Int(12 * fps)).map { index in
            let time = 6 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            return (time, direction, director.afterDrop.kick)
        }
    }

    static func map(returnAt seconds: Double, confidence: Float = 1) -> SongMap {
        DirectorDropTests.map(
            before: .main, at: drop,
            moments: [DeepMap.Moment(kind: .bassReturn, seconds: seconds, confidence: confidence)])
    }

    /// On its beat the return fires a kick wave larger than the two bars' before it and lifts
    /// the kick's floor, with no burst, comet or release; the drop after it bursts and lifts
    /// the floor further, and its first kicks' waves, which Kick Throw throws by, are no
    /// smaller than the return's. Bass Return at 0 answers nothing.
    /// Mutations: starting its lift at the drop's size fails the floors'; not
    /// raising the kick to the floor on the return's own frame fails the wave's.
    @Test func aBassReturnIsAnsweredLighterThanADrop() throws {
        // A kick whose verb is thrown releases the body itself (ADR 0487), not the return.
        var base = TuningValues()
        base[.drumVerbs] = 0
        let frames = Self.play(Self.map(returnAt: Self.back), base: base)
        let answered = frames.filter { $0.direction.bassReturn > 0 }
        #expect(answered.count == 1, "\(answered.map(\.seconds))")
        let answer = try #require(answered.first)
        #expect(abs(answer.seconds - Self.back) <= 0.05 + 1e-9, "\(answer.seconds)")
        let waves = frames.filter {
            $0.seconds < answer.seconds && $0.seconds >= answer.seconds - 8 * Self.beat
        }.map(\.direction.kickWave)
        #expect(answer.direction.kickWave > waves.max() ?? 0, "\(answer.direction.kickWave)")
        let near = frames.filter { abs($0.seconds - Self.back) <= 2 * Self.beat }
        #expect(near.allSatisfy { $0.direction.burst == 0 && $0.direction.comet == 0 })
        #expect(near.allSatisfy { $0.direction.release == 0 })
        let burst = try #require(frames.first { $0.direction.burst > 0 })
        // The drop fires on its first beat, at the frame after.
        #expect(burst.seconds >= Self.drop && burst.seconds <= Self.drop + Self.beat)
        #expect(answer.floor > 0 && answer.floor <= SongPlan.bassReturnSizes.upperBound)
        #expect(answer.floor < burst.floor, "\(answer.floor) against \(burst.floor)")
        // Kick Throw throws by the kick's wave, so the return's throw is no harder than the
        // drop's first kicks'.
        let dropWaves = frames.filter {
            $0.seconds > burst.seconds && $0.seconds <= burst.seconds + 8 * Self.beat
        }.map(\.direction.kickWave)
        #expect(
            answer.direction.kickWave <= dropWaves.max() ?? 0,
            "\(answer.direction.kickWave) against \(dropWaves)")
        var off = TuningValues()
        off[.bassReturn] = 0
        #expect(
            Self.play(Self.map(returnAt: Self.back), base: off).allSatisfy {
                $0.direction.bassReturn == 0
            })
    }

    /// A return within a bar before the drop is the drop's: the drop bursts and nothing else
    /// answers it.
    /// Mutation: without the score's check against the planned events, it answers both.
    @Test func aReturnAtADropIsTheDrops() {
        let frames = Self.play(Self.map(returnAt: Self.drop - 3 * Self.beat))
        #expect(frames.allSatisfy { $0.direction.bassReturn == 0 })
        #expect(frames.contains { $0.direction.burst > 0 })
    }

    /// No build leads into a return: the plan prepares nothing before it, so the flock is not
    /// gathered or the camera pushed in, and fires it once, on its beat.
    /// Mutation: preparing over its last 4 beats, as for a drop, fails the preparation's.
    @Test func noBuildLeadsIntoAReturn() {
        var plan = SongPlan(
            map: Self.map(returnAt: Self.back), families: [], phraseBeats: 16)
        var time = 6.0
        var steps: [(seconds: Double, step: SongPlan.Step)] = []
        while time < Self.back + 0.2 {
            steps.append((time, plan.advance(to: time, dt: 0.05, leadBeats: 4)))
            time += 0.05
        }
        #expect(steps.allSatisfy { $0.step.prepare == 0 })
        let fired = steps.filter { $0.step.bassReturn != nil }
        #expect(fired.count == 1 && fired[0].step.bassReturn?.seconds == Self.back)
        #expect(fired.allSatisfy { $0.seconds >= Self.back && $0.seconds < Self.back + 0.05 })
    }

    /// After a return the kick's throw, each particle its own way, is lifted (ADR 0450), most
    /// on the return's beat and falling with its share, with no frame's lift under 1 or not
    /// finite; before it and at Bass Return 0 the lift is 1 on every frame, as before.
    @Test func aReturnLiftsTheKicksThrow() {
        let frames = Self.play(Self.map(returnAt: Self.back))
        let lifts = frames.map(\.direction.kickThrowLift)
        #expect(lifts.allSatisfy { $0.isFinite && $0 >= 1 })
        #expect(
            frames.filter { $0.seconds < Self.back }.allSatisfy {
                $0.direction.kickThrowLift == 1
            })
        let answer = frames.first { $0.direction.bassReturn > 0 }
        #expect(
            (answer?.direction.kickThrowLift ?? 1) > 1.5,
            "\(answer?.direction.kickThrowLift ?? 0)")
        var off = TuningValues()
        off[.bassReturn] = 0
        #expect(
            Self.play(Self.map(returnAt: Self.back), base: off).allSatisfy {
                $0.direction.kickThrowLift == 1
            })
    }
}
