import Foundation
import Metadata
import Testing

@testable import Analysis
@testable import Fixtures

/// A reading's course over the track (`Course`, ADR 0496), and the acid line's in the map.
struct CourseTests {
    static let rateHz = 48_000.0

    /// The map of `samples` at `rateHz`, as the mapper makes it.
    static func map(_ samples: [Float]) -> SongMap {
        let builder = SongMapBuilder(rateHz: rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.finish(durationSeconds: Double(samples.count) / rateHz)
    }

    /// 4 s of silence, a resonant line whose filter opens from 250 Hz to 3.4 kHz over 24 s,
    /// and 4 s of silence.
    static let risingLine: [Float] = {
        let silence = [Float](repeating: 0, count: Int(4 * rateHz))
        return silence
            + acidFilterSweep(
                startCutoffHz: 250, endCutoffHz: 3_400, q: 9, seconds: 24, rate: rateHz)
            + silence
    }()

    /// A line that opens over the track gives a course present where it plays (the tracker
    /// loses this generator's resonance past about 2.5 kHz, at 23 s), rising, its high over its
    /// low and its peak late; a groove with no resonance gives none. Fails if
    /// the builder stores no course (`deepMap.acid` left unset).
    @Test func theMapStoresTheAcidLinesCourse() throws {
        let course = try #require(Self.map(Self.risingLine).deep?.acid)
        #expect(course.isPresent(at: 10) && course.isPresent(at: 20))
        #expect(!course.isPresent(at: 1) && !course.isPresent(at: 31))
        #expect(course.value(at: 1) == 0)
        #expect(course.value(at: 20) > course.value(at: 8) + 0.2)
        #expect(course.high > course.low + 0.2)
        #expect(course.low <= course.middle && course.middle <= course.high)
        #expect(course.peakSeconds > 14 && course.peakSeconds < 24)
        var audio = SongAudio(seconds: 24)
        audio.groove(bars: 0..<12, bpm: 128, kick: 0.5, hat: 0.1)
        #expect(audio.map.deep != nil && audio.map.deep?.acid == nil)
    }

    /// The low, middle and high are the 10th, 50th and 90th percentiles of the present
    /// seconds, the peak the middle of the brightest seconds; a gap under the hold is joined, a
    /// run under it dropped, and a value outside every stretch is 0.
    @Test func theRangeAndPeakAreTheCoursesOwn() throws {
        var values = [Float](repeating: 0.2, count: 40)
        for second in 8..<17 { values[second] = 0.9 }
        var heard = [Bool](repeating: true, count: 40)
        for second in [0, 1, 20, 21, 30, 31, 32, 33, 34, 36, 37, 38, 39] { heard[second] = false }
        let course = try #require(
            Course(values: values, heard: heard, heldSeconds: 4, durationSeconds: 39.5))
        // 2 to 30 present, the gap at 20 joined; 35 too short.
        #expect(
            course.present == [SoundLayers.Stretch(startSeconds: 2, endSeconds: 30)])
        #expect(course.value(at: 0.5) == 0 && course.value(at: 35) == 0)
        #expect(abs(course.low - 0.2) < 0.01 && abs(course.middle - 0.2) < 0.01)
        #expect(abs(course.high - 0.9) < 0.01)
        #expect(course.peakSeconds == 12.5)
        #expect(abs(course.mean(from: 10, to: 15) - 0.9) < 0.01)
        #expect(
            Course(
                values: values, heard: [Bool](repeating: false, count: 40), heldSeconds: 4,
                durationSeconds: 40) == nil)
    }

    /// A map of the revision before the course is never read as this revision's, so it is made
    /// again; handed on meanwhile it has no course, and the director reads the line live. A
    /// map with a course comes back with it, its range and peak found again. Fails without the
    /// revision's bump, or if the deep map doesn't encode its course.
    @Test func aMapOfTheShapeBeforeTheCourseIsMadeAgain() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("song-maps-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }  // try?: a scratch folder
        let stamp = FileStamp(sizeBytes: 1000, modifiedSeconds: 1_700_000_000)
        var audio = SongAudio(seconds: 20)
        audio.groove(bars: 0..<10, bpm: 128, kick: 0.5, hat: 0.1)
        let groove = audio.map
        #expect(SongMapStore.analysisRevision == 8)
        SongMapStore(
            directory: directory, capacityBytes: SongMapStore.capacityBytes,
            revision: SongMapStore.analysisRevision - 1
        ).store(groove, path: "/music/a.flac", stamp: stamp)
        let store = SongMapStore(directory: directory)
        #expect(store.map(path: "/music/a.flac", stamp: stamp) == nil)
        #expect(store.olderMap(path: "/music/a.flac", stamp: stamp)?.deep?.acid == nil)
        var withCourse = groove
        withCourse.deep?.acid = Course(
            values: (0..<20).map { Float($0) / 20 }, heard: (0..<20).map { $0 >= 4 },
            heldSeconds: 4, durationSeconds: 20)
        store.store(withCourse, path: "/music/a.flac", stamp: stamp)
        let course = try #require(store.map(path: "/music/a.flac", stamp: stamp)?.deep?.acid)
        #expect(course == withCourse.deep?.acid)
        #expect(course.high > course.low && course.peakSeconds > 14)
    }
}
