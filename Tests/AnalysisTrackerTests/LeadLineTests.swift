import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// Where one line leads (`LeadLine`, ADR 0557), on generated audio: no real track was measured.
@Suite struct LeadLineTests {
    static let length = 24.0

    /// Strummed chords, a bass and drums at 120 BPM.
    static let band: [Float] = {
        let chords: [[Double]] = [
            [45, 52, 57, 60, 64], [41, 48, 53, 57, 60], [48, 52, 55, 60, 64], [43, 50, 55, 59, 62],
        ]
        var strums = [Float](repeating: 0, count: Int(length * TrackerAudio.rateHz))
        for voice in 0..<5 {
            let part = TrackerAudio.saw(seconds: length, gain: 0.06) {
                TrackerAudio.hz(chords[Int($0 / 2) % 4][voice])
            }
            for index in strums.indices {
                let strum = (Double(index) / TrackerAudio.rateHz)
                    .truncatingRemainder(dividingBy: 0.25)
                strums[index] += part[index] * Float(0.3 + 0.7 * exp(-strum / 0.12))
            }
        }
        let bass = TrackerAudio.saw(seconds: length, gain: 0.2) {
            TrackerAudio.hz([33, 29, 36, 31][Int($0 / 2) % 4])
        }
        var drums = SongAudio(seconds: length)
        drums.drums(
            bars: 0..<Int(length / 2), bpm: 120, kick: [0, 8, 10], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14])
        return TrackerAudio.mix(strums, bass, drums.samples.map { $0 * 0.5 })
    }()

    /// A note of the lead: when it starts and how long it is, in seconds, its key, and how many
    /// semitones off it is bent from.
    struct Note {
        var start, length, key, bend: Double
        init(_ start: Double, _ length: Double, _ key: Double, bend: Double = 0) {
            (self.start, self.length, self.key, self.bend) = (start, length, key, bend)
        }
    }

    /// Two phrases with a rest after each, over 8 s.
    static let phrases = [
        Note(0, 0.3, 69), Note(0.3, 0.3, 72), Note(0.6, 0.9, 76, bend: -2), Note(1.6, 0.25, 74),
        Note(1.85, 0.25, 72), Note(2.1, 1.1, 74, bend: -1), Note(4, 0.25, 76),
        Note(4.25, 0.25, 79), Note(4.5, 1.4, 81, bend: -2), Note(6, 0.3, 79),
        Note(6.3, 0.9, 76, bend: -1),
    ]
    /// The phrases on a distorted guitar, or `sung`: lower, with a wide vibrato and moving vowels.
    static func voice(gain: Double, sung: Bool = false) -> [Float] {
        func sounding(_ seconds: Double) -> (note: Note, since: Double)? {
            let at = seconds.truncatingRemainder(dividingBy: 8)
            return phrases.first { $0.start <= at && at < $0.start + $0.length }
                .map { ($0, at - $0.start) }
        }
        let raw = TrackerAudio.saw(seconds: length, gain: gain) { seconds in
            guard let (note, since) = sounding(seconds) else { return 440 }
            let bend = note.bend * max(0, 1 - since / 0.25)
            let vibrato = since > 0.35 ? (sung ? 0.5 : 0.25) * sin(2 * .pi * 5.5 * since) : 0
            return TrackerAudio.hz(note.key + bend + vibrato - (sung ? 5 : 0))
        }
        let shaped = raw.indices.map { index -> Float in
            guard let (note, since) = sounding(Double(index) / TrackerAudio.rateHz) else {
                return 0
            }
            return raw[index] * Float(min(since / 0.01, 1) * min((note.length - since) / 0.03, 1))
        }
        return sung
            ? TrackerAudio.filtered(shaped, q: 3) { 700 + 500 * sin($0 * 3) }
            : shaped.map { tanh(3 * $0) / 3 }
    }

    /// Three held voices whose chord changes every 3 s, swelling every 5: a pad.
    static let pad: [Float] = {
        let chords: [[Double]] = [[57, 60, 64], [53, 57, 60], [55, 60, 64], [55, 59, 62]]
        let voices = (0..<3).map { voice in
            TrackerAudio.saw(seconds: length, gain: 0.1) {
                TrackerAudio.hz(chords[Int($0 / 3) % 4][voice])
            }
        }
        let mixed = TrackerAudio.mix(voices[0], voices[1], voices[2])
        return mixed.indices.map {
            mixed[$0] * Float(0.6 + 0.4 * sin(2 * .pi * Double($0) / TrackerAudio.rateHz / 5))
        }
    }()

    /// The mean of the lead's course over `samples`, 0 with none.
    static func leads(_ samples: [Float]) -> Float {
        let lead = NoteCoursesTests.deep(samples)?.lead
        let mean = lead?.mean(from: 0, to: length) ?? 0
        print("lead line \(mean) \(String(describing: lead?.range))")
        return mean
    }

    /// A guitar that bends, holds and rests leads the band it plays over, the more the further
    /// it stands over it, and so does a sung line; the band alone, whose top notes the tracker
    /// follows as surely, has no line, and a pad's top note hardly one. Fails if the course
    /// takes the melody's confidence alone.
    @Test func aBentAndPhrasedLineLeadsAndABandDoesNot() {
        let loud = Self.leads(TrackerAudio.mix(Self.band, Self.voice(gain: 0.3)))
        let quiet = Self.leads(TrackerAudio.mix(Self.band, Self.voice(gain: 0.07)))
        let sung = Self.leads(TrackerAudio.mix(Self.band, Self.voice(gain: 0.3, sung: true)))
        #expect(loud > 0.8 && sung > 0.5, "\(loud), \(sung)")
        #expect(quiet > 0.2 && quiet < loud - 0.1, "\(quiet)")
        #expect(Self.leads(Self.band) == 0)
        #expect(Self.leads(Self.pad) < 0.25)
    }

    /// The line is present where it plays: a band all through, the guitar from 8 s to 16 s.
    @Test func theCourseIsPresentWhereTheLinePlays() throws {
        var guitar = Self.voice(gain: 0.2)
        for index in guitar.indices {
            let seconds = Double(index) / TrackerAudio.rateHz
            if !(8.0..<16.0).contains(seconds) { guitar[index] = 0 }
        }
        let deep = try #require(NoteCoursesTests.deep(TrackerAudio.mix(Self.band, guitar)))
        let lead = try #require(deep.lead)
        #expect(lead.isPresent(at: 10) && lead.isPresent(at: 14), "\(lead.present)")
        #expect(!lead.isPresent(at: 3) && !lead.isPresent(at: 21), "\(lead.present)")
        let coded = try PropertyListDecoder().decode(
            Course.self, from: PropertyListEncoder().encode(lead))
        #expect(coded == lead)
    }

    /// A track longer than what was heard of it has no line where none was heard. Fails if the
    /// seconds past the last one heard are read.
    @Test func aTrackLongerThanWasHeardHasNoLineAfter() {
        #expect(LeadLine().course(durationSeconds: 60) == nil)
    }
}
