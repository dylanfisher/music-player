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

    /// 4 s of silence, an acid line whose filter opens over 24 s from a third of its height, and
    /// 4 s of silence.
    static let risingLine: [Float] = {
        let silence = [Float](repeating: 0, count: Int(4 * rateHz))
        return silence
            + acidLine(seconds: 24, rate: rateHz, closedHz: 1_000) { 1.0 / 3 + 2.0 / 3 * $0 }
            + silence
    }()

    /// A line that opens over the track gives a course present where it plays, once it has been
    /// heard to travel for a few seconds, rising, its high over its low and its peak late; a
    /// groove with no resonance gives none. Fails if the builder stores no course
    /// (`deepMap.acid` left unset).
    @Test func theMapStoresTheAcidLinesCourse() throws {
        let course = try #require(Self.map(Self.risingLine).deep?.acid)
        #expect(course.isPresent(at: 10) && course.isPresent(at: 20))
        #expect(!course.isPresent(at: 1) && !course.isPresent(at: 31))
        #expect(course.value(at: 1) == 0)
        #expect(course.value(at: 20) > course.value(at: 8) + 0.2)
        #expect(
            course.high > course.low + 0.2,
            "\((0..<32).map { Int(100 * course.value(at: Double($0))) })")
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
        #expect(SongMapStore.analysisRevision == 21)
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

    /// 128 BPM, a bar of 1.875 s, 40 bars: a kick on every beat but bars 12 to 16, where it
    /// stops, and 20 to 24, where it plays every second beat; hats from bar 8, on the offbeats
    /// and from bar 24 on the sixteenths; and a snare break over bars 28 to 36, rolls between
    /// its backbeats.
    static let drumsBar = 4 * 60.0 / 128
    static let drums: SongMap = {
        var audio = SongAudio(seconds: 40 * drumsBar)
        func kicks(_ bars: Range<Int>, _ steps: [Int]) {
            audio.drums(bars: bars, bpm: 128, kick: steps, snare: [])
        }
        kicks(0..<12, [0, 4, 8, 12])
        kicks(16..<20, [0, 4, 8, 12])
        kicks(20..<24, [0, 8])
        kicks(24..<40, [0, 4, 8, 12])
        audio.drums(bars: 8..<24, bpm: 128, kick: [], snare: [], hat: [2, 6, 10, 14])
        audio.drums(bars: 24..<28, bpm: 128, kick: [], snare: [], hat: Array(0..<16))
        audio.drums(
            bars: 28..<36, bpm: 128, kick: [], snare: [2, 4, 6, 7, 10, 12, 13, 14, 15])
        return audio.map
    }()

    /// The middle of bar `bar` of `drums`, in seconds.
    static func middle(ofBar bar: Int) -> Double { (Double(bar) + 0.5) * drumsBar }

    /// The hats' course is present from the bar they come in, not before, and highest where
    /// they play sixteenths. Fails if the pass drops the accent tracker's rate.
    @Test func theMapStoresTheHatsCourse() throws {
        let hats = try #require(Self.drums.deep?.hats)
        let start = try #require(hats.present.first?.startSeconds)
        #expect(abs(start - 8 * Self.drumsBar) <= 1.5, "\(start)")
        #expect(!hats.isPresent(at: Self.middle(ofBar: 4)))
        #expect(
            hats.value(at: Self.middle(ofBar: 26)) > 2 * hats.value(at: Self.middle(ofBar: 10)))
        #expect(hats.high > hats.low + 0.1, "\(hats.range)")
    }

    /// The kick's course counts four hits a bar while it plays, none where it stops and two at
    /// half time; the snare's is present in the break alone, with the break's density, whose
    /// peak is in it. Without the trackers there is none. Fails if a hit is placed by the
    /// hop that reported it, or the hits aren't counted on the grid's bar.
    @Test func theMapStoresTheDrumsPattern() throws {
        let deep = try #require(Self.drums.deep)
        let kick = try #require(deep.kick)
        func hits(_ course: Course, _ bar: Int) -> Float {
            course.value(at: Self.middle(ofBar: bar)) * DrumReading.fullHits
        }
        #expect(abs(hits(kick, 6) - 4) < 0.3 && abs(hits(kick, 18) - 4) < 0.3)
        #expect(hits(kick, 14) < 0.2 && abs(hits(kick, 22) - 2) < 0.3, "\(hits(kick, 22))")
        #expect(abs(kick.middle * DrumReading.fullHits - 4) < 0.3)
        let snare = try #require(deep.snare)
        #expect(snare.isPresent(at: Self.middle(ofBar: 32)))
        #expect(!snare.isPresent(at: Self.middle(ofBar: 20)))
        let breaks = try #require(deep.breaks)
        #expect(
            breaks.peakSeconds > 28 * Self.drumsBar && breaks.peakSeconds < 37 * Self.drumsBar,
            "\(breaks.peakSeconds)")
        #expect(
            breaks.high > 0.6 && !breaks.isPresent(at: Self.middle(ofBar: 6)), "\(breaks.range)")
        var pad = SongAudio(seconds: 24)
        pad.pad(from: 0, to: 24, gain: 0.3)
        let still = try #require(pad.map.deep)
        #expect(still.hats == nil && still.kick == nil && still.snare == nil)
        #expect(still.tomClap == nil && still.breaks == nil)
    }

    /// The mids' range is wide where a pad swells over the track and narrow where it holds,
    /// and none where nothing sounds; every new reading comes back from the store's coding.
    @Test func theMapStoresTheBandsOwnRange() throws {
        var audio = SongAudio(seconds: 40)
        audio.swell(from: 0, to: 40, startGain: 0.01, endGain: 0.6)
        let swell = try #require(audio.map.deep?.mids)
        #expect(swell.low < swell.middle && swell.middle < swell.high)
        var held = SongAudio(seconds: 40)
        held.pad(from: 0, to: 40, gain: 0.3)
        let flat = try #require(held.map.deep?.mids)
        #expect(swell.high - swell.low > 4 * (flat.high - flat.low), "\(swell) \(flat)")
        #expect(SongAudio(seconds: 20).map.deep?.mids == nil)
        let deep = try #require(Self.drums.deep)
        let coded = try PropertyListDecoder().decode(
            DeepMap.self, from: PropertyListEncoder().encode(deep))
        #expect(coded == deep && coded.breaks != nil && coded.highs != nil)
    }
}
