import Foundation
import Testing

@testable import Analysis

/// The melody by harmonic-summation salience (ADR 0261), on generated tones.
@Suite struct MelodyTrackerTests {
    /// A stepping line: each of `keys` for `noteSeconds`, round and round.
    static func line(_ keys: [Double], noteSeconds: Double) -> (Double) -> Double {
        { TrackerAudio.hz(keys[Int($0 / noteSeconds) % keys.count]) }
    }

    static func key(_ keys: [Double], noteSeconds: Double, at seconds: Double) -> Double {
        keys[Int(seconds / noteSeconds) % keys.count]
    }

    /// The readings after `from` seconds, with the times they describe: the window ends at
    /// the hop's time, so the time it is centered on is half a window earlier.
    static func readings(_ samples: [Float], from: Double) -> [(seconds: Double, MelodyReading)] {
        var made: [(Double, MelodyReading)] = []
        let half = Double(StruckNotes.points / 2) / TrackerAudio.rateHz
        TrackerAudio.analyze(samples) { seconds, features in
            if seconds - half >= from { made.append((seconds - half, features.melody)) }
        }
        return made
    }

    static let tune: [Double] = [69, 72, 76, 74, 71, 67, 72, 77]

    /// A held drone under a quieter stepping sawtooth: the melody is the sawtooth's notes.
    @Test func aDroneAndAQuieterSteppingSawtoothFollowTheSawtooth() {
        let seconds = 24.0
        let drone = TrackerAudio.saw(seconds: seconds, gain: 0.3) { _ in TrackerAudio.hz(57) }
        let lead = TrackerAudio.saw(
            seconds: seconds, gain: 0.12, Self.line(Self.tune, noteSeconds: 0.3))
        let readings = Self.readings(TrackerAudio.mix(drone, lead), from: 6)
        let confident = readings.filter { $0.1.confidence >= 0.5 }
        let right = confident.filter {
            abs(Double($0.1.key) - Self.key(Self.tune, noteSeconds: 0.3, at: $0.seconds)) < 0.5
        }
        #expect(Double(confident.count) >= 0.5 * Double(readings.count), "\(confident.count)")
        #expect(Double(right.count) >= 0.85 * Double(confident.count), "\(right.count)")
    }

    /// A drone alone is no melody once it has held for a few beats.
    @Test func aDroneAloneIsNearZero() {
        let drone = TrackerAudio.saw(seconds: 16, gain: 0.3) { _ in TrackerAudio.hz(57) }
        let readings = Self.readings(drone, from: 6)
        let loud = readings.filter { $0.1.confidence > 0.1 }
        #expect(loud.isEmpty, "\(loud.count) of \(readings.count), first \(loud.first?.1 as Any)")
    }

    /// A louder bass line under a lead: the melody is the lead, not a harmonic of the bass.
    @Test func aBassWithALeadAboveItDoesNotReportTheBasssHarmonic() {
        let seconds = 20.0
        let bassKeys: [Double] = [33, 33, 40, 38]
        let bass = TrackerAudio.saw(
            seconds: seconds, gain: 0.35, Self.line(bassKeys, noteSeconds: 0.6))
        let lead = TrackerAudio.saw(
            seconds: seconds, gain: 0.1, Self.line(Self.tune, noteSeconds: 0.3))
        let readings = Self.readings(TrackerAudio.mix(bass, lead), from: 4)
        let confident = readings.filter { $0.1.confidence >= 0.5 }
        let onLead = confident.filter {
            abs(Double($0.1.key) - Self.key(Self.tune, noteSeconds: 0.3, at: $0.seconds)) < 0.5
        }
        #expect(Double(confident.count) >= 0.5 * Double(readings.count), "\(confident.count)")
        #expect(Double(onLead.count) >= 0.85 * Double(confident.count), "\(onLead.count)")
    }

    /// A louder bass line from A2 up, under the lead: the melody is still the lead. The
    /// bass's partials reach the lead's register, which a bass at A1 keeps clear of.
    @Test func aBassFromA2UpUnderALeadLeavesTheLeadTheMelody() {
        let seconds = 20.0
        let bassKeys: [Double] = [45, 45, 52, 50]
        let bass = TrackerAudio.saw(
            seconds: seconds, gain: 0.35, Self.line(bassKeys, noteSeconds: 0.6))
        let lead = TrackerAudio.saw(
            seconds: seconds, gain: 0.1, Self.line(Self.tune, noteSeconds: 0.3))
        let readings = Self.readings(TrackerAudio.mix(bass, lead), from: 4)
        let confident = readings.filter { $0.1.confidence >= 0.5 }
        let onLead = confident.filter {
            abs(Double($0.1.key) - Self.key(Self.tune, noteSeconds: 0.3, at: $0.seconds)) < 0.5
        }
        #expect(Double(confident.count) >= 0.5 * Double(readings.count), "\(confident.count)")
        #expect(
            Double(onLead.count) >= 0.85 * Double(confident.count),
            "\(onLead.count) of \(confident.count), keys \(Set(confident.map { Int($0.1.key.rounded()) }).sorted())"
        )
    }

    /// A held chord of three sawtooths is no melody. Its partials that nearly coincide (A3's
    /// third and E4's second, 0.7 Hz apart) swell and fade at one pitch slowly enough to read
    /// as fresh notes for half a second at a time (ADR 0261): bounded here so it can't grow.
    @Test func aHeldChordIsNoMelody() {
        let chord = TrackerAudio.mix(
            TrackerAudio.saw(seconds: 12, gain: 0.15) { _ in TrackerAudio.hz(57) },
            TrackerAudio.saw(seconds: 12, gain: 0.15) { _ in TrackerAudio.hz(61) },
            TrackerAudio.saw(seconds: 12, gain: 0.15) { _ in TrackerAudio.hz(64) })
        let readings = Self.readings(chord, from: 4)
        let loud = readings.filter { $0.1.confidence >= 0.3 }
        #expect(loud.count <= 80, "\(loud.count) of \(readings.count)")
        withKnownIssue("a held chord's beating partials read as fresh notes") {
            #expect(loud.isEmpty, "\(loud.count), first \(loud.first?.1 as Any)")
        }
    }

    /// Silence has no melody.
    @Test func silenceHasNone() {
        let readings = Self.readings([Float](repeating: 0, count: 44_100 * 3), from: 0)
        #expect(readings.allSatisfy { $0.1 == .none })
    }
}
