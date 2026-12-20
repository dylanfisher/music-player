import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The track's reverb answered with how long its trails last (`SpaceAnswer`, ADR 0471), on
/// generated maps.
@Suite(.largeStack) struct SpaceAnswerTests {
    /// The hard generated track with a deep map whose reverb is `seconds`, sure at
    /// `confidence`.
    static func map(reverb seconds: Float, confidence: Float = 0.8) -> SongMap {
        var map = SongFollowerTests.deepened(PartTraitsTests.hard.map)
        map.deep?.reverbSeconds = seconds
        map.deep?.reverbConfidence = confidence
        return map
    }

    /// The director's frames over 16 s of `map` at Space Answer `lever`.
    static func frames(_ map: SongMap, lever: Double) -> [DirectorTests.Frame] {
        var base = TuningValues()
        base[.spaceAnswer] = lever
        return DirectorTests.run(
            seconds: 16, base: base, director: Director(seed: 5), map: map,
            source: DirectorTests.hard)
    }

    /// A long reverb reads wet, a short one dry, a middle one or an unsure one neither.
    @Test func theReverbReadsWetOrDry() {
        #expect(SpaceAnswer.wetness(seconds: 2.5, confidence: 1) == 1)
        #expect(SpaceAnswer.wetness(seconds: 0.3, confidence: 1) == -1)
        #expect(SpaceAnswer.wetness(seconds: 0.8, confidence: 1) == 0)
        #expect(SpaceAnswer.wetness(seconds: 3, confidence: 0.1) == 0)
        #expect(SpaceAnswer.wetness(seconds: 0, confidence: 1) == 0)
    }

    /// Over a wet track the streaks and slow trails last longer than over a dry one, and
    /// longer than with the answer off; at Space Answer 0 a wet map changes nothing.
    @Test func aWetTrackLengthensTheTrailsAndADryOneShortensThem() {
        let wet = Self.frames(Self.map(reverb: 3), lever: 1)
        let dry = Self.frames(Self.map(reverb: 0.25), lever: 1)
        let still = Self.frames(Self.map(reverb: 3), lever: 0)
        let none = Self.frames(Self.map(reverb: 0, confidence: 0), lever: 0)
        let late = wet.indices.filter { wet[$0].time > 8 }
        func mean(_ frames: [DirectorTests.Frame], _ value: (Direction) -> Float) -> Float {
            late.reduce(0) { $0 + value(frames[$1].direction) } / Float(late.count)
        }
        // The streaks' length is clamped to its range, which this hard track's often reaches.
        #expect(mean(wet, \.streakFrames) > mean(still, \.streakFrames))
        #expect(mean(dry, \.streakFrames) < mean(still, \.streakFrames) / 1.2)
        for index in late {
            let (w, d, s) = (wet[index].direction, dry[index].direction, still[index].direction)
            #expect(w.streakFrames >= s.streakFrames && s.streakFrames >= d.streakFrames)
            #expect(w.ambience.trailSeconds > d.ambience.trailSeconds)
            #expect(w.space > 0.9 && d.space < -0.9)
        }
        #expect(
            zip(still, none).allSatisfy {
                PartTraitsTests.text(of: $0.direction) == PartTraitsTests.text(of: $1.direction)
            })
        // It comes in over about a bar, not at once.
        let first = wet.first { $0.direction.space > 0 }!
        #expect(first.direction.space < 0.1)
    }
}
