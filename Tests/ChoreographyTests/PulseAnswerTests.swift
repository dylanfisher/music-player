import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The flock answering the deep map's pulse stretches at their own rate (`PulseAnswer`, ADR
/// 0465), on generated maps.
@Suite(.largeStack) struct PulseAnswerTests {
    /// A stretch of `kind` from 30 s to 60 s at `rateHz`, 9 dB deep, sure at `confidence`, in the
    /// band `groups`, all of them by default.
    static func pulse(
        _ kind: DeepMap.Pulse.Kind, rateHz: Double = 2, confidence: Float = 0.8,
        groups: Int = 0b1111
    ) -> DeepMap.Pulse {
        DeepMap.Pulse(
            startSeconds: 30, endSeconds: 60, kind: kind, groups: groups, depthDB: 9,
            periodBeats: nil, rateHz: rateHz, confidence: confidence)
    }

    /// The hard generated track with a deep map holding `pulses`.
    static func map(_ pulses: [DeepMap.Pulse]) -> SongMap {
        var map = SongFollowerTests.deepened(PartTraitsTests.hard.map)
        map.deep?.pulses = pulses
        return map
    }

    /// The director's frames over 60 s of `map` at Pulse Answer `lever`.
    static func frames(_ map: SongMap, lever: Double) -> [DirectorTests.Frame] {
        var base = TuningValues()
        base[.pulseAnswer] = lever
        // The answers' budget (ADR 0482) would hold this answer back in a quiet part.
        base[.answerBudget] = 0
        return DirectorTests.run(
            seconds: 60, base: base, director: Director(seed: 5), map: map,
            source: DirectorTests.hard)
    }

    /// The times a phase from 0 to 1 wraps over `values`.
    static func wraps(_ values: [Float]) -> Int {
        zip(values, values.dropFirst()).filter { $1 < $0 - 0.5 }.count
    }

    /// In the director, a sure sidechain's rate is the breath's: its phase wraps twice a
    /// second at 2 Hz and its beat is the pulse's period. Before the stretch, and under the
    /// confidence floor throughout, the output is the output at Pulse Answer 0.
    @Test func aSureStretchSetsTheBreathsRateAndNothingElseMoves() {
        let still = Self.frames(Self.map([Self.pulse(.sidechain)]), lever: 0)
        let sure = Self.frames(Self.map([Self.pulse(.sidechain)]), lever: 1)
        let unsure = Self.frames(Self.map([Self.pulse(.sidechain, confidence: 0.3)]), lever: 1)
        func same(_ one: DirectorTests.Frame, _ other: DirectorTests.Frame) -> Bool {
            PartTraitsTests.text(of: one.direction) == PartTraitsTests.text(of: other.direction)
        }
        let inside = sure.filter { (40..<58).contains($0.time) }.map(\.direction)
        #expect(inside.allSatisfy { $0.answers.x > 0.99 && $0.breath.z == 0.5 })
        #expect(abs(Self.wraps(inside.map(\.breath.y)) - 36) <= 1)
        let before = zip(sure, still).filter { $0.0.time < 29.5 }
        #expect(!before.isEmpty)
        #expect(before.allSatisfy { same($0.0, $0.1) })
        #expect(zip(unsure, still).allSatisfy { same($0.0, $0.1) })
    }

    /// A tremolo the budget of answers holds back to under half its size still swells the body, at
    /// the size it is left; and what the budget leaves a sure one follows the music. Fails if the
    /// breath's handover reads the answer's size.
    @Test func aPulseHeldBackStillSwellsTheBody() {
        var answer = PulseAnswer()
        var direction = Direction(base: TuningValues())
        for index in 0..<(10 * 60) {
            direction = Direction(base: TuningValues())
            direction.breath = SIMD4(1, 0, 0.5, 1)
            answer.step(
                [Self.pulse(.tremolo, rateHz: 4)], at: 40 + Double(index) / 60, lever: 0.3,
                clock: BeatClock(), dt: 1 / 60)
            answer.apply(to: &direction, open: 1, drives: 1)
        }
        #expect(abs(direction.breath.x - 0.3) < 0.01, "\(direction.breath)")
        #expect(direction.breath.z == 0.25)
        #expect(abs(direction.pulseLumps.x - 0.3) < 0.01, "\(direction.pulseLumps)")
        #expect(answer.kept(drives: 1) > 0.6)
        #expect(answer.kept(drives: 0) == 0)
    }

    /// A gate on the hats alone swells the body, and its lumps, less far than one on the mids and
    /// the highs, which swells it whole. Fails if the pulse's band groups aren't read.
    @Test func aPulseSwellsTheBodyByHowMuchOfTheMixItIsIn() {
        func swell(_ groups: Int) -> SIMD2<Float> {
            var answer = PulseAnswer()
            var direction = Direction(base: TuningValues())
            for index in 0..<(10 * 60) {
                answer.step(
                    [Self.pulse(.gate, rateHz: 4, groups: groups)],
                    at: 40 + Double(index) / 60, lever: 1, clock: BeatClock(), dt: 1 / 60)
                direction = Direction(base: TuningValues())
                answer.apply(to: &direction, open: 1, drives: 1)
            }
            return SIMD2(direction.breath.x, direction.pulseLumps.x)
        }
        let (whole, hats) = (swell(0b1110), swell(0b1000))
        #expect(whole.x > 0.99 && whole.y > 0.9, "\(whole)")
        let share = hats / whole
        #expect(
            abs(share.x - PulseAnswer.narrow) < 0.01 && abs(share.y - PulseAnswer.narrow) < 0.01)
        #expect(PulseAnswer.breadth(Self.pulse(.sidechain, groups: 0b0011)) == 1)
    }

    /// Calm, soft or slow music has no lumps, and driven music has them whole (rule 6).
    @Test func onlyDrivenMusicHasLumps() {
        func drives(_ hardness: Float, _ pace: Float, _ calm: Float) -> Float {
            PulseAnswer.drives(
                TrackCharacter.Traits(hardness: hardness, pace: pace, drops: 0, calm: calm))
        }
        #expect(drives(0.32, 0.9, 0) == 1)
        #expect(drives(0.06, 0.64, 0.17) == 0)
        #expect(drives(0.8, 0.18, 0.58) == 0)
        #expect(drives(0.8, 0.9, 1) == 0)
    }

    /// A wobble swings the flow's strength at its rate, 3 Hz: six crossings of its middle a
    /// second; outside the stretch the strength is the director's.
    @Test func aWobbleSwingsTheFlowAtItsRate() {
        var answer = PulseAnswer()
        let pulses = [Self.pulse(.wobble, rateHz: 3)]
        let dt: Float = 1.0 / 60
        var swings: [Float] = []
        for index in 0..<(80 * 60) {
            let time = Double(index) / 60
            answer.step(pulses, at: time, lever: 1, clock: BeatClock(), dt: dt)
            var direction = Direction(base: TuningValues())
            let flow = direction.flowStrength
            answer.apply(to: &direction, open: 1)
            if (40..<50).contains(time) { swings.append(direction.flowStrength - flow) }
            if time < 30 || time > 72 { #expect(direction.flowStrength == flow) }
        }
        let crossings = zip(swings, swings.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
        #expect(abs(crossings - 60) <= 1)
        let flow = Direction(base: TuningValues()).flowStrength
        #expect(swings.max()! > 0.5 * PulseAnswer.flowSwing * flow)
    }
}
