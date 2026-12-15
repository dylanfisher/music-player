import Foundation
import Testing

@testable import Analysis

/// The acid sweep from the bass (ADR 0261), on generated tones.
@Suite struct SweepTrackerTests {
    /// The readings after `from` seconds.
    static func readings(_ samples: [Float], from: Double) -> [SweepReading] {
        var made: [SweepReading] = []
        TrackerAudio.analyze(samples) { seconds, features in
            if seconds >= from { made.append(features.sweep) }
        }
        return made
    }

    /// The share of `readings` at least `confidence` sure; the tests count in shares of the
    /// tracker's trust, the most it reports.
    static func share(_ readings: [SweepReading], over confidence: Float) -> Double {
        Double(readings.filter { $0.confidence >= confidence }.count) / Double(readings.count)
    }

    /// From `low` to `high` and back, exponentially, every `seconds`.
    static func swing(_ low: Double, _ high: Double, seconds: Double) -> (Double) -> Double {
        { low * pow(high / low, 0.5 - 0.5 * cos(2 * .pi * $0 / seconds)) }
    }

    /// A sawtooth at one pitch through a resonant filter swept up and back every 2 s is a
    /// sweep, and its cycle is 2 s.
    @Test func aSawtoothThroughASweptFilterIsASweep() {
        let saw = TrackerAudio.saw(seconds: 12, gain: 0.4) { _ in TrackerAudio.hz(45) }
        let readings = Self.readings(
            TrackerAudio.filtered(saw, q: 8, Self.swing(300, 3000, seconds: 2)), from: 3)
        #expect(
            Self.share(readings, over: 0.5 * SweepReading.trust) >= 0.7,
            "\(Self.share(readings, over: 0.5 * SweepReading.trust))")
        let cycles = readings.map(\.cycleSeconds).filter { $0 > 0 }.sorted()
        let median = cycles.isEmpty ? 0 : cycles[cycles.count / 2]
        #expect(abs(median - 2) < 0.3, "cycle \(median) s")
        #expect(abs(readings.last!.cycleBeats(beatSeconds: 0.5) - 4) < 0.6)
    }

    /// A fixed filter under a pitch gliding an octave up and back is no sweep: the resonance
    /// stays where the filter is.
    @Test func aFixedFilterWithAGlidingPitchIsNot() {
        let saw = TrackerAudio.saw(seconds: 12, gain: 0.4, Self.swing(80, 160, seconds: 3))
        let readings = Self.readings(TrackerAudio.filtered(saw, q: 8) { _ in 800 }, from: 3)
        #expect(
            Self.share(readings, over: 0.3 * SweepReading.trust) <= 0.05,
            "\(Self.share(readings, over: 0.3 * SweepReading.trust))")
    }

    /// An acid line from A1, a new note every sixteenth at 130 BPM, through a resonant filter
    /// swept up and back every 4 s: the notes change under it, and it is still a sweep.
    @Test func aSteppingAcidLineFromA1IsASweep() {
        let keys: [Double] = [33, 33, 45, 36, 33, 40, 33, 43]
        let sixteenth = 60 / 130.0 / 4
        let saw = TrackerAudio.saw(seconds: 16, gain: 0.4) {
            TrackerAudio.hz(keys[Int($0 / sixteenth) % keys.count])
        }
        let readings = Self.readings(
            TrackerAudio.filtered(saw, q: 8, Self.swing(300, 3000, seconds: 4)), from: 4)
        #expect(
            Self.share(readings, over: 0.5 * SweepReading.trust) >= 0.5,
            "\(Self.share(readings, over: 0.5 * SweepReading.trust))")
    }

    /// A held chord through a fixed filter is no sweep, however its partials beat.
    @Test func aHeldChordThroughAFixedFilterIsNot() {
        let chord = TrackerAudio.mix(
            TrackerAudio.saw(seconds: 12, gain: 0.2) { _ in TrackerAudio.hz(45) },
            TrackerAudio.saw(seconds: 12, gain: 0.2) { _ in TrackerAudio.hz(52) },
            TrackerAudio.saw(seconds: 12, gain: 0.2) { _ in TrackerAudio.hz(57) })
        let readings = Self.readings(TrackerAudio.filtered(chord, q: 2) { _ in 800 }, from: 3)
        #expect(
            Self.share(readings, over: 0.3 * SweepReading.trust) <= 0.05,
            "\(Self.share(readings, over: 0.3 * SweepReading.trust))")
    }

    /// A sine swept as a resonance would be has no harmonics, so no sweep.
    @Test func aSineIsNot() {
        let sine = TrackerAudio.sine(seconds: 10, gain: 0.4, Self.swing(110, 1100, seconds: 2))
        let readings = Self.readings(sine, from: 2)
        #expect(
            readings.allSatisfy { $0.confidence < 0.1 * SweepReading.trust },
            "\(Self.share(readings, over: 0.1 * SweepReading.trust))")
    }

    /// The extent of the readings, their median and highest.
    static func extents(_ readings: [SweepReading]) -> (median: Float, highest: Float) {
        let sorted = readings.map(\.extentOctaves).sorted()
        return (sorted[sorted.count / 2], sorted.last!)
    }

    /// A resonance that stays at 800 Hz while, for 50 ms every 0.7 s, a hop or
    /// a few read another harmonic far above, is no sweep: the extent is the travel of a
    /// resonance, not a jump between harmonics.
    @Test func aSteadyResonanceWithHopsToAnotherHarmonicIsNot() {
        let saw = TrackerAudio.saw(seconds: 6, gain: 0.4) { _ in TrackerAudio.hz(45) }
        let jumping = TrackerAudio.filtered(saw, q: 8) {
            $0.truncatingRemainder(dividingBy: 0.7) < 0.05 ? 2400 : 800
        }
        let readings = Self.readings(jumping, from: 2)
        let median = Self.extents(readings).median
        #expect(median < 0.3, "median extent \(median)")
        #expect(
            Self.share(readings, over: 0.3 * SweepReading.trust) <= 0.05,
            "\(Self.share(readings, over: 0.3 * SweepReading.trust))")
    }

    /// A filter swept from 300 to 3000 Hz over bars still reads its travel: its extent over
    /// two seconds is a good part of the octaves the filter covers in them.
    @Test func aFilterSweptOverBarsKeepsItsExtent() {
        let saw = TrackerAudio.saw(seconds: 8, gain: 0.4) { _ in TrackerAudio.hz(45) }
        let readings = Self.readings(
            TrackerAudio.filtered(saw, q: 8, Self.swing(300, 3000, seconds: 4)), from: 2)
        let (median, highest) = Self.extents(readings)
        #expect(median > 1.2 && highest > 1.5 && highest < 3.5, "extent \(median), \(highest)")
    }

    /// The sweep is a hint: however sure it is, it never reaches the confidence that leads.
    @Test func theSweepCannotLead() {
        #expect(SweepReading.trust < TrackerRun.leading)
    }
}
