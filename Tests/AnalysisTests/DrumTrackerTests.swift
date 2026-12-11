import Foundation
import Testing

@testable import Analysis

/// The drums and their pattern (ADR 0261), on generated drums and on hits given as values.
@Suite struct DrumTrackerTests {
    static let bpm = 120.0
    static let beatSeconds = 60 / bpm

    /// The drum readings of `audio` with the seconds of each hop's end.
    static func readings(_ samples: [Float]) -> [(seconds: Double, DrumReading)] {
        var made: [(Double, DrumReading)] = []
        TrackerAudio.analyze(samples, hop: LiveAnalyzer.hopSamples) { seconds, features in
            made.append((seconds, features.drums))
        }
        return made
    }

    /// Hits of each kind a bar from bar `from` on.
    static func perBar(
        _ readings: [(seconds: Double, DrumReading)], from: Int, _ hit: (DrumReading) -> Float
    ) -> Double {
        let start = SongAudio.seconds(ofBar: from, bpm: bpm)
        let counted = readings.filter { $0.seconds >= start }
        let bars = (counted.last!.seconds - start) / (4 * beatSeconds)
        return Double(counted.filter { hit($0.1) > 0 }.count) / bars
    }

    /// A held bass, A1, a sawtooth through a gentle low-pass at 400 Hz, for `seconds`.
    static func bass(seconds: Double) -> [Float] {
        TrackerAudio.filtered(TrackerAudio.saw(seconds: seconds, gain: 0.5) { _ in 55 }, q: 0.7) {
            _ in 400
        }
    }

    /// A kick on each beat, a snare on 2 and 4 and a hat on each off-beat, over a held bass:
    /// four kicks, two snares and four hats a bar.
    @Test func aGrooveOverAHeldBassCountsEachDrum() {
        var audio = SongAudio(seconds: 32)
        for index in 0..<64 {
            let seconds = Double(index) * Self.beatSeconds
            audio.kick(at: seconds, gain: 0.6)
            if index % 2 == 1 { audio.snare(at: seconds, gain: 0.4) }
            audio.hat(at: seconds + Self.beatSeconds / 2, gain: 0.3)
        }
        let readings = Self.readings(TrackerAudio.mix(audio.samples, Self.bass(seconds: 32)))
        let kicks = Self.perBar(readings, from: 1) { $0.kick }
        let snares = Self.perBar(readings, from: 1) { $0.snare }
        let hats = Self.perBar(readings, from: 1) { $0.hat }
        #expect(abs(kicks - 4) <= 0.3, "\(kicks) kicks a bar")
        #expect(abs(snares - 2) <= 0.5, "\(snares) snares a bar")
        #expect(abs(hats - 4) <= 0.5, "\(hats) hats a bar")
        #expect(readings.allSatisfy { $0.1.snareConfidence <= DrumTracker.snareTrust })
    }

    /// The held bass alone strikes no kick: its median masks it.
    @Test func aHeldBassAloneIsNoKick() {
        let readings = Self.readings(Self.bass(seconds: 12)).filter { $0.seconds > 1 }
        #expect(readings.allSatisfy { $0.1.kick == 0 && $0.1.snare == 0 })
    }

    /// Hits as values: a kick on every beat for `beats` beats from `from`, and a snare on
    /// each beat `accentEvery` beats apart, at each hop of 10 ms.
    static func pattern(
        beats: Int, kicksFrom from: Int = 0, accentEvery: Int?
    ) -> [(beat: Double, PatternReading)] {
        var pattern = DrumPattern()
        var made: [(Double, PatternReading)] = []
        let hopBeats = 0.01 / beatSeconds
        var beat = 0.0
        var lastBeat = -1
        while beat < Double(beats) {
            var drums = DrumReading.none
            let whole = Int(beat.rounded(.down))
            if whole != lastBeat {
                lastBeat = whole
                if whole >= from { drums.kick = 0.5 }
                if let accentEvery, whole % accentEvery == accentEvery - 1 { drums.snare = 1 }
            }
            made.append(
                (beat, pattern.advance(drums: drums, beat: BeatTime(beat: beat, beatSeconds: 0.5))))
            beat += hopBeats
        }
        return made
    }

    /// A snare every 8th beat over a kick on each: the pattern's cycle is 8 beats, trusted
    /// only after three of them, and its accent is high on the snare's beat.
    @Test func anAccentEveryEightBeatsIsAnEightBeatCycle() {
        let readings = Self.pattern(beats: 64, accentEvery: 8)
        #expect(readings.filter { $0.beat < 23.5 }.allSatisfy { $0.1.cycleBeats != 8 })
        let late = readings.filter { $0.beat > 32 }
        #expect(late.allSatisfy { $0.1.cycleBeats == 8 }, "\(late.first!.1)")
        let onSnare = late.filter { $0.beat.truncatingRemainder(dividingBy: 8) == 7 }
        #expect(onSnare.allSatisfy { $0.1.accent > 2 })
        #expect(late.last!.1.confidence > 0.5)
    }

    /// The same snare every 4th beat is a 4-beat cycle: the 8-beat fold's halves agree.
    @Test func anAccentEveryFourBeatsIsAFourBeatCycle() {
        let late = Self.pattern(beats: 64, accentEvery: 4).filter { $0.beat > 32 }
        #expect(late.allSatisfy { $0.1.cycleBeats == 4 }, "\(late.first!.1)")
    }

    /// Kicks coming in on every beat at beat 16 are four on the floor from six beats on, and
    /// enter once.
    @Test func theKickEntersAsFourOnTheFloor() {
        let readings = Self.pattern(beats: 40, kicksFrom: 16, accentEvery: nil)
        #expect(readings.filter { $0.beat < 21 }.allSatisfy { !$0.1.fourOnTheFloor })
        #expect(readings.filter { $0.beat > 23.5 }.allSatisfy { $0.1.fourOnTheFloor })
        let entered = readings.filter(\.1.kickEntered)
        #expect(entered.count == 1)
        #expect(entered.first.map { $0.beat > 21 && $0.beat < 23.5 } == true)
    }
}
