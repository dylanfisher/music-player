import Foundation
import Testing

@testable import Analysis

/// What the deep map reads of a drop against what follows and precedes it (99v-a): a fake, a
/// build, a stop (`DropReader`), on frames written by hand as `DeepMapTests.restBeforeADrop`
/// writes them, at 120 BPM: a beat of 0.5 s, a bar of 2 s.
@Suite struct DropReadingTests {
    static let beat = 0.5
    static let bar = 2.0
    static let grid = BeatGrid(firstSeconds: 0, beatSeconds: beat, count: 120, confidence: 0.9)

    /// 60 s of frames whose level, low bands and onsets a second `frame` gives at each time.
    static func frames(
        _ frame: (Double) -> (level: Float, low: Float, onsets: Float)
    ) -> MomentFinder.Frames {
        let values = (0..<600).map { frame(Double($0) * SongMap.frameSeconds) }
        return MomentFinder.Frames(
            level: values.map(\.level), low: values.map(\.low),
            intensity: values.map(\.level), onsetRate: values.map(\.onsets),
            bands: Array(repeating: 0, count: values.count * LiveAnalyzer.bandCount),
            frameSeconds: SongMap.frameSeconds)
    }

    static let build = (level: Float(0.6), low: Float(0.3), onsets: Float(4))
    static let full = (level: Float(0.9), low: Float(0.9), onsets: Float(8))

    /// The readings of a build to 20 s and drop parts from each of `drops` to the next, the
    /// last to the end, with `moments` the deep map's.
    static func read(
        _ frames: MomentFinder.Frames, drops: [Double] = [20], before: SongSection.Kind = .build,
        moments: [DeepMap.Moment] = []
    ) -> [DeepMap.DropReading] {
        let starts = [0] + drops
        let sections = starts.indices.map { index in
            SongSection(
                startSeconds: starts[index],
                endSeconds: index + 1 < starts.count ? starts[index + 1] : 60,
                kind: index == 0 ? before : .drop, intensity: 0.5, rise: 0.3)
        }
        return DropReader.read(
            frames, sections: sections, deep: moments, beat: TrackBeat(grid: grid, spans: nil))
    }

    /// The full beat for one bar at 20 s, falling back into the build for three, then the
    /// real drop at 28 s that holds: the first is a fake and the second is not.
    @Test func aDropThatFallsBackIsAFakeAndTheOneAfterIsReal() throws {
        let real = 20 + 4 * Self.bar
        let frames = Self.frames { seconds in
            seconds >= 20 && seconds < 20 + Self.bar || seconds >= real ? Self.full : Self.build
        }
        let readings = Self.read(frames, drops: [20, real])
        #expect(readings.map(\.section) == [1, 2])
        #expect(readings[0].fake >= 0.8, "\(readings)")
        #expect(readings[1].fake == 0, "\(readings)")
    }

    /// A drop as the last part, half a second from the end, where the bars it is checked
    /// against lie past the last frame, is read as no fake, and reading it doesn't trap.
    @Test func aDropAtTheEndIsReadWithoutTheBarsAfterIt() throws {
        let frames = Self.frames { $0 >= 59.5 ? Self.full : Self.build }
        let last = try #require(Self.read(frames, drops: [59.5]).first)
        #expect(last.fake == 0, "\(last)")
    }

    /// A riser from 12 s to the drop and a roll over its last two bars build to it: the build
    /// starts with the riser and is more tense than the map's build part alone; a main part
    /// with neither has no build.
    @Test func aRiserBuildsToTheDrop() throws {
        let frames = Self.frames { $0 >= 20 ? Self.full : Self.build }
        let riser = DeepMap.Moment(kind: .riser, seconds: 12, endSeconds: 19.6, confidence: 0.8)
        let roll = DeepMap.Moment(kind: .roll, seconds: 16, endSeconds: 20, confidence: 0.4)
        let built = try #require(Self.read(frames, moments: [riser, roll]).first)
        #expect(abs((built.buildStart ?? 0) - 12) < 0.01, "\(built)")
        #expect(built.tension > DropReader.buildPart, "\(built)")
        let part = try #require(Self.read(frames).first)
        #expect(part.buildStart == 0 && part.tension == DropReader.buildPart, "\(part)")
        let none = try #require(Self.read(frames, before: .main).first)
        #expect(none.buildStart == nil && none.tension == 0, "\(none)")
    }

    /// The bass out for the two beats before the hit, over a riser that keeps the level up, is
    /// a stop of two beats; a build whose bass is out for all its eight bars has none.
    @Test func aStopOfTwoBeatsBeforeTheHit() throws {
        let stopped = Self.frames { seconds in
            if seconds >= 20 { return Self.full }
            return seconds >= 20 - 2 * Self.beat ? (0.6, 0.05, 2) : Self.build
        }
        let stop = try #require(Self.read(stopped).first)
        #expect(stop.seconds == 20, "\(stop)")
        #expect(abs((stop.stopStart ?? 0) - 19) < 0.11, "\(stop)")
        #expect(abs((stop.stopBeats ?? 0) - 2) < 0.25, "\(stop)")
        let bassless = Self.frames { $0 >= 20 ? Self.full : $0 >= 4 ? (0.6, 0.05, 4) : Self.build }
        let none = try #require(Self.read(bassless).first)
        #expect(none.stopStart == nil && none.stopBeats == nil, "\(none)")
    }
}
