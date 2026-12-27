import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// Each section's rhythm shaping the background pulse (`RhythmAnswer`, ADR 0474), on a
/// hand-built map of one main part at 138 BPM whose grid starts on a downbeat at 0, played
/// with Pulse Period 0, so the reference pulses on every beat.
@Suite(.largeStack) struct RhythmAnswerTests {
    static let beat = SongPlanTests.beat
    static let fps = 60.0
    /// Where the answer has eased in, and where the run ends.
    static let settled = 10.0
    static let end = 16.0

    /// The map with its one section read as `rhythm` at `swing`, as sure as `confidence`.
    static func map(
        _ rhythm: DeepMap.SectionReading.Rhythm, swing: Float = 0, confidence: Float = 0.5
    ) -> SongMap {
        DirectorPhraseTests.map(duration: 20) {
            var deep = DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
            deep.readings[0].rhythm = rhythm
            deep.readings[0].swing = swing
            deep.readings[0].rhythmConfidence = confidence
            return deep
        }
    }

    /// Each frame of playing `map` from 2 s to `end` at Rhythm Answer `lever`.
    static func play(_ map: SongMap, lever: Float) -> [(seconds: Double, direction: Direction)] {
        var base = TuningValues()
        base[.rhythmAnswer] = Double(lever)
        base[.pulsePeriod] = 0
        var director = DirectorPhraseTests.director(map, at: 2, base: base)
        return (1...Int((end - 2) * fps)).map { index in
            let time = 2 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            return (time, direction)
        }
    }

    /// The beats, counted from the downbeat at 0, at which the low pulse rose sharply once the
    /// answer has settled.
    static func pulses(_ run: [(seconds: Double, direction: Direction)]) -> [Double] {
        zip(run, run.dropFirst()).compactMap { before, now in
            guard now.seconds >= settled, let low = now.direction.lowOnset,
                low > (before.direction.lowOnset ?? 0) + 0.3
            else { return nil }
            return now.seconds / beat
        }
    }

    static let fourOff = play(map(.fourOnTheFloor), lever: 0)

    /// Four on the floor is the reference: at any lever the director is as at 0.
    @Test func fourOnTheFloorIsUnchangedAtAnyLever() {
        for lever: Float in [0.5, 1] {
            let on = Self.play(Self.map(.fourOnTheFloor), lever: lever)
            for (one, other) in zip(on, Self.fourOff) {
                #expect(
                    PartTraitsTests.text(of: one.direction)
                        == PartTraitsTests.text(of: other.direction), "\(one.seconds)")
            }
        }
    }

    /// At Rhythm Answer 0 a half-time section's director is the four on the floor's; at 1 it
    /// pulses on every second beat and on no other, where four on the floor pulses on each.
    @Test func halfTimePulsesOnEverySecondBeat() {
        let off = Self.play(Self.map(.halfTime), lever: 0)
        for (one, other) in zip(off, Self.fourOff) {
            #expect(
                PartTraitsTests.text(of: one.direction)
                    == PartTraitsTests.text(of: other.direction), "\(one.seconds)")
        }
        let every = Self.pulses(Self.fourOff).map { Int($0.rounded(.down)) }
        let second = Self.pulses(Self.play(Self.map(.halfTime), lever: 1))
            .map { Int($0.rounded(.down)) }
        #expect(every.count >= 10, "\(every)")
        #expect(second.count >= 5, "\(second)")
        #expect(second.allSatisfy { $0 % 2 == 0 }, "\(second)")
        #expect(zip(second, second.dropFirst()).allSatisfy { $1 - $0 == 2 }, "\(second)")
    }

    /// A section with no pulse lets the beat's pulse go: the low pulse and the breath fade out.
    @Test func noPulseFadesTheBeatsPulse() throws {
        let on = Self.play(Self.map(.noPulse), lever: 1).filter { $0.seconds >= Self.settled }
        let off = Self.fourOff.filter { $0.seconds >= Self.settled }
        let offLow = off.compactMap(\.direction.lowOnset).max() ?? 0
        #expect(offLow > 0.5)
        #expect(on.allSatisfy { ($0.direction.lowOnset ?? 0) < 0.05 * offLow })
        let offBreath = try #require(off.map(\.direction.breath.x).max())
        #expect(offBreath > 0)
        #expect(on.allSatisfy { $0.direction.breath.x < 0.05 * offBreath })
    }

    /// A rhythm the map is hardly sure of takes the pulse only as far as it is sure: read at a fifth
    /// of `sure`, no pulse leaves the low pulse and the breath most of their size, and half time
    /// still breathes, slower and hardly larger. Fails if `rhythmConfidence` isn't read.
    @Test func anUnsureRhythmTakesLittleOfThePulse() throws {
        func settled(_ map: SongMap, lever: Float = 1) -> [Direction] {
            Self.play(map, lever: lever).filter { $0.seconds >= Self.settled }.map(\.direction)
        }
        func most(_ run: [Direction], _ value: (Direction) -> Float) throws -> Float {
            try #require(run.map(value).max())
        }
        let fifth = RhythmAnswer.sure / 5
        let off = settled(Self.map(.noPulse), lever: 0)
        let unsure = settled(Self.map(.noPulse, confidence: fifth))
        #expect(unsure.allSatisfy { abs($0.rhythm - 0.2) < 0.01 })
        for value: (Direction) -> Float in [{ $0.lowOnset ?? 0 }, { $0.breath.x }] {
            let share = try most(unsure, value) / most(off, value)
            #expect(abs(share - 0.8) < 0.05, "\(share)")
        }
        let slow = settled(Self.map(.halfTime, confidence: fifth))
        let breath = try most(slow) { $0.breath.x } / most(off) { $0.breath.x }
        #expect(abs(breath - 1.05) < 0.02, "\(breath)")
    }

    /// A swung breakbeat's off-beat pulses land later than a straight one's by its swing: an
    /// eighth's off-beat a sixth of a beat at a full triplet.
    @Test func aSwungOffBeatLandsLaterByItsSwing() {
        func offBeats(_ swing: Float) -> [Double] {
            Self.pulses(Self.play(Self.map(.breakbeat, swing: swing), lever: 1)).filter {
                let part = $0 - $0.rounded(.down)
                return part > 0.3 && part < 0.85
            }
        }
        let (straight, swung) = (offBeats(0), offBeats(0.6))
        #expect(straight.count >= 4 && straight.count == swung.count, "\(straight) \(swung)")
        let late = zip(straight, swung).map { $1 - $0 }
        let frame = 1 / Self.fps / Self.beat
        #expect(
            late.allSatisfy { abs($0 - 0.6 / 6) <= frame + 1e-6 },
            "\(late), a frame \(frame) beats")
    }

    /// The times a breakbeat's pulse rises from 8 s to 20 s with the map's `hits`, the sound
    /// 30 ms behind the position, at Own Rhythm `lever`.
    static func ownPulses(_ hits: [DeepMap.Hits.Hit], lever: Float) throws -> [Double] {
        let map = map(.breakbeat)
        var deep = try #require(map.deep)
        deep.hits = DeepMap.Hits(hits)
        var answer = RhythmAnswer()
        var (before, rises): (Float, [Double]) = (0, [])
        let fps = 120.0
        for frame in 1...Int(20 * fps) {
            let time = Double(frame) / fps
            answer.step(
                deep, bars: deep.bars, at: time + 0.03, lever: 1, ownLever: lever, heard: time,
                period: 1, beat: Float(beat), dt: Float(1 / fps))
            if time > 8, answer.pulse > before + 1e-4 { rises.append(time) }
            before = answer.pulse
        }
        return rises
    }

    /// A swung break whose kicks and snares fall off the fixed pattern pulses on each of them as it
    /// sounds, and on nothing else; a beat whose hits are gone gets the pattern's place back; and at
    /// 0 the hits change nothing.
    @Test func aBreakPulsesOnItsOwnHitsAndThePatternStandsIn() throws {
        // In beats of a bar: swung 16ths before three and four, and a late second snare.
        let figure: [(at: Double, drum: DeepMap.Hits.Drum)] = [
            (0, .kick), (1.04, .snare), (1.79, .kick), (2.29, .kick), (3.05, .snare),
        ]
        let bars = Int(20 / Self.beat / 4) + 1
        let hits = (0..<bars).flatMap { bar in
            // Bar 7 has lost its second half.
            figure.filter { bar != 7 || $0.at < 1.5 }.map {
                DeepMap.Hits.Hit(
                    seconds: (4 * Double(bar) + $0.at) * Self.beat, drum: $0.drum, strength: 0.6,
                    confidence: 0.4)
            }
        }
        let rises = try Self.ownPulses(hits, lever: 1)
        let sounding = hits.map(\.seconds).filter { $0 > 8.02 && $0 < 19.98 }
        let own = rises.filter { rise in sounding.contains { rise >= $0 && rise < $0 + 0.02 } }
        #expect(own.count == sounding.count, "\(own.count) of \(sounding.count)")
        let others = rises.filter { !own.contains($0) }.map { $0 / Self.beat }
        #expect(!others.isEmpty && others.allSatisfy { $0 > 29.5 && $0 < 32 }, "\(others)")

        let without = try Self.ownPulses([], lever: 1)
        #expect(try Self.ownPulses(hits, lever: 0) == without)
        #expect(without != rises)
    }
}
