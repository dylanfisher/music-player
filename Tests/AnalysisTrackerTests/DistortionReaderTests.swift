import Foundation
import Testing

@testable import Analysis

/// The course the map keeps of how distorted the sound is (`DistortionReader`, ADR 0512), on
/// generated tones.
@Suite struct DistortionReaderTests {
    static let seconds = 6.0

    /// The sum of a sine at each of `hz`, even in level, its peak at `gain`.
    static func tones(_ hz: [Double], gain: Double) -> [Float] {
        let parts = hz.map { hz in TrackerAudio.sine(seconds: seconds, gain: 1) { _ in hz } }
        let sum = parts.dropFirst().reduce(parts[0]) { TrackerAudio.mix($0, $1) }
        let peak = sum.reduce(0) { max($0, abs($1)) }
        return sum.map { $0 / peak * Float(gain) }
    }

    /// Hiss of a normal spread, as tape's is.
    static func hiss(gain: Double) -> [Float] {
        var random = SystemSeeded(state: 0x0512)
        return (0..<Int(seconds * TrackerAudio.rateHz)).map { _ in
            let size = (-2 * log(Double.random(in: 1e-9..<1, using: &random))).squareRoot()
            return Float(gain * size * cos(2 * .pi * Double.random(in: 0..<1, using: &random)))
        }
    }

    private struct SystemSeeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    static func course(_ samples: [Float]) throws -> Course {
        try #require(NoteCoursesTests.deep(samples)?.distortion)
    }

    /// Two clean notes, then the same two clipped hard at the same peak: a low course, then a
    /// high one, as the range over the track says. Fails if either cue is read alone, or the
    /// pass doesn't store the course.
    @Test func clippingATonePutsItsCourseUp() throws {
        let clean = Self.tones([110, 165], gain: 0.8)
        let clipped = clean.map { min(max($0 * 20, -0.8), 0.8) }
        let course = try Self.course(clean + clipped)
        let (before, after) = (course.mean(from: 1, to: 5), course.mean(from: 7, to: 11))
        #expect(before < 0.05 && after > 0.8, "\(before), \(after)")
        #expect(course.low < 0.05 && course.high > 0.8, "\(course.range)")
    }

    /// Sound that is only loud, or only hissy, isn't distorted: a dense clean chord at full
    /// level, hiss alone and hiss under a chord. Fails if loudness, or a flat spectrum with the
    /// peaks noise has, counts.
    @Test func loudAndHissySoundReadsClean() throws {
        let chord = [220, 277.2, 329.6, 440, 554.4]
        let sounds = [
            "loud": Self.tones(chord, gain: 1), "hiss": Self.hiss(gain: 0.1),
            "hiss under a chord": TrackerAudio.mix(
                Self.tones(chord, gain: 0.5), Self.hiss(gain: 0.03)),
        ]
        for (name, samples) in sounds {
            let course = try Self.course(samples)
            #expect(course.high < 0.1, "\(name): \(course.range)")
        }
    }
}
