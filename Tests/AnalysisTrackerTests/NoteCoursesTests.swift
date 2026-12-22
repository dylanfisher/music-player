import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The courses the map keeps of the melody's register, the bass's pitch and the filter's
/// sweep (`NoteCourses`, ADR 0507), on generated tones.
@Suite struct NoteCoursesTests {
    /// The deep map of `samples`, as the mapper makes it.
    static func deep(_ samples: [Float]) -> DeepMap? {
        let builder = SongMapBuilder(rateHz: TrackerAudio.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.finish(
            durationSeconds: Double(samples.count) / TrackerAudio.rateHz
        ).deep
    }

    /// 48 s: a tune an octave higher every 16 s, over a bass line that drops an octave and a
    /// half at 32 s.
    static let song: DeepMap? = {
        func line(_ keys: [Double], each: Double, _ shift: @escaping (Double) -> Double)
            -> (Double) -> Double
        {
            { TrackerAudio.hz(keys[Int($0 / each) % keys.count] + shift($0)) }
        }
        let tune = TrackerAudio.saw(
            seconds: 48, gain: 0.12,
            line([60, 63, 67, 65, 62, 58, 63, 68], each: 0.3) { 12 * Double(Int($0 / 16)) })
        let bass = TrackerAudio.saw(
            seconds: 48, gain: 0.3, line([47, 47, 50, 45], each: 0.6) { $0 < 32 ? 0 : -18 })
        return deep(TrackerAudio.mix(tune, bass))
    }()

    /// The register climbs with the tune, section by section, its high and its peak in the
    /// last. Fails if the pass doesn't run the melody's tracker, or keeps the unsure hops.
    @Test func theMelodysRegisterIsHighestWhereItClimbsTo() throws {
        let course = try #require(Self.song?.register)
        let means = [2.0, 18, 34].map { course.mean(from: $0, to: $0 + 12) }
        let wanted = [63.25, 75.25, 87.25].map { NoteCourses.register(ofKey: Float($0)) }
        #expect(zip(means, wanted).allSatisfy { abs($0 - $1) < 0.05 }, "\(means), \(wanted)")
        #expect(course.peakSeconds > 32, "\(course.peakSeconds)")
        #expect(course.high > course.low + 0.3, "\(course.range)")
    }

    /// The bass's drop is read, an octave and a half on its scale. Fails if the bass's pitch
    /// asks for a resonance over it, as a plain sawtooth hasn't.
    @Test func theBasssDropIsRead() throws {
        let course = try #require(Self.song?.bassPitch)
        let (before, after) = (course.mean(from: 4, to: 30), course.mean(from: 34, to: 46))
        let scale = NoteCourses.bass(ofHz: 80) - NoteCourses.bass(ofHz: 40)
        #expect(abs(before - after - 1.5 * scale) < 0.08, "\(before), \(after)")
    }

    /// A filter swept over the second half alone is present there alone, by how far it goes.
    @Test func theSweepIsPresentWhereTheFilterMoves() throws {
        let saw = TrackerAudio.saw(seconds: 32, gain: 0.4) { _ in TrackerAudio.hz(45) }
        let swept = TrackerAudio.filtered(saw, q: 8) {
            $0 < 16 ? 800 : 300 * pow(10, 0.5 - 0.5 * cos(2 * .pi * $0 / 4))
        }
        let course = try #require(Self.deep(swept)?.sweep)
        #expect(course.isPresent(at: 24) && !course.isPresent(at: 8), "\(course.present)")
        #expect(course.middle > 0.3, "\(course.range)")
    }

    /// A pitch the trackers aren't sure of stores nothing: drums and noise give no course, and
    /// a tune with no bass under it has no bass. Fails without the sure readings' bars, or if a
    /// lead's octave below counts as a bass.
    @Test func anUnsurePitchStoresNothing() throws {
        var drums = SongAudio(seconds: 24)
        drums.groove(bars: 0..<12, bpm: 128, kick: 0.5, hat: 0.1)
        drums.noise(from: 0, to: 24, startGain: 0.1, endGain: 0.1)
        let still = try #require(Self.deep(drums.samples))
        #expect(
            still.register == nil && still.sweep == nil, "\(String(describing: still.register))")
        #expect(still.bassPitch == nil, "\(String(describing: still.bassPitch?.range))")
        let lead = TrackerAudio.saw(seconds: 12, gain: 0.2) {
            TrackerAudio.hz([69, 72, 76, 74][Int($0 / 0.3) % 4])
        }
        let alone = try #require(Self.deep(lead))
        #expect(alone.register != nil)
        #expect(alone.bassPitch == nil, "\(String(describing: alone.bassPitch?.range))")
    }

    /// The courses come back from the store's coding.
    @Test func theCoursesAreCoded() throws {
        let deep = try #require(Self.song)
        let coded = try PropertyListDecoder().decode(
            DeepMap.self, from: PropertyListEncoder().encode(deep))
        #expect(coded == deep && coded.register != nil && coded.bassPitch != nil)
    }
}
