import Foundation
import Testing

@testable import Analysis

/// Bass returns (ADR 0437): the low end and the level stepping up after seconds of a
/// thinned-out low end (`BassReturns`), on frames written by hand as `DropReadingTests` writes
/// them, at 120 BPM: a beat of 0.5 s, a bar of 2 s. A kick on every beat ripples the low end
/// by 0.1 throughout, as a beat's does.
@Suite struct BassReturnTests {
    static let grid = DropReadingTests.grid
    static let back = 31.0

    /// The low end on a beat's kick, `low` on the beat and 0.1 under it between.
    static func kicked(_ low: Float, _ seconds: Double) -> Float {
        seconds.truncatingRemainder(dividingBy: 0.5) < 0.15 ? low : low - 0.1
    }

    /// Full from the start, the low end thinned out from 20 s, and `then` from `back` on.
    static func track(
        thinned: Float = 0.62, then: (Double) -> (level: Float, low: Float) = { _ in (0.94, 0.88) }
    ) -> MomentFinder.Frames {
        DropReadingTests.frames { seconds in
            let (level, low): (Float, Float) =
                seconds < 20 ? (0.93, 0.88) : seconds < back ? (0.87, thinned) : then(seconds)
            return (level, kicked(low, seconds), 6)
        }
    }

    static func find(_ frames: MomentFinder.Frames, drops: [Double] = []) -> [DeepMap.Moment] {
        BassReturns.find(frames, beat: TrackBeat(grid: grid, spans: nil), drops: drops)
    }

    /// Chubrub's shape at 0:49: 11 s with the low end 0.26 under the beat's, then back, is one
    /// return on its beat. Without a grid it is none, as a forte after a soft passage is none.
    /// Mutation: a least step of 0.3, not 0.15, finds no return.
    @Test func theBassComingBackAfterAThinnedStretchIsAReturn() {
        let found = Self.find(Self.track())
        #expect(found.map(\.kind) == [.bassReturn], "\(found)")
        #expect(found.map(\.seconds) == [Self.back], "\(found)")
        #expect(found.allSatisfy { $0.confidence > 0.5 }, "\(found)")
        #expect(
            BassReturns.find(Self.track(), beat: TrackBeat(grid: nil, spans: nil), drops: [])
                .isEmpty)
    }

    /// The same stretch with the low end and the level climbing back over 3 s, a swell, and
    /// one loud low note at its end held a second, are no
    /// returns; nor is a low end that never thinned, whose level alone steps up.
    /// Mutation: without the checks that the step comes within a second and holds, the swell
    /// and the note are returns.
    @Test func aSwellALoudNoteOrNoThinningIsNoReturn() {
        let swell = Self.track { seconds in
            let into = Float(min((seconds - Self.back) / 3, 1))
            return (0.87 + 0.07 * into, 0.62 + 0.26 * into)
        }
        let note = Self.track { seconds in
            let rung = Float(seconds - Self.back)
            return rung < 1 ? (0.99, 0.95) : (0.87, 0.62)
        }
        let unthinned = Self.track(thinned: 0.86)
        for (name, frames) in [("swell", swell), ("note", note), ("unthinned", unthinned)] {
            #expect(Self.find(frames).isEmpty, "\(name): \(Self.find(frames))")
        }
    }

    /// A return within a bar of a drop's hit, or with a drop inside its thinned stretch, is the
    /// drop's: no second moment.
    /// Mutation: without the drops' check, both are returns.
    @Test func aReturnAtADropIsTheDrops() {
        #expect(Self.find(Self.track(), drops: [Self.back + 1.5]).isEmpty)
        #expect(Self.find(Self.track(), drops: [Self.back - 3]).isEmpty)
        #expect(Self.find(Self.track(), drops: [Self.back - 12]).count == 1)
    }

    /// The bass entering for the first time, after an intro with no low end, is the music
    /// starting, not a return.
    /// Mutation: without the check for the bass before the stretch, it is one.
    @Test func theBassEnteringForTheFirstTimeIsNoReturn() {
        let entering = DropReadingTests.frames { seconds in
            seconds < Self.back
                ? (0.87, Self.kicked(0.62, seconds), 6) : (0.94, Self.kicked(0.88, seconds), 6)
        }
        #expect(Self.find(entering).isEmpty, "\(Self.find(entering))")
    }

    /// A smaller step of the low end, 0.11 after 7 s thinned, is a return when the map's
    /// intensity jumps 0.3 with it, as at a short breakdown's end, and none when the intensity
    /// holds.
    @Test func aSmallerStepWithTheIntensityJumpingIsAReturn() {
        func track(dipped: Float) -> MomentFinder.Frames {
            let thinned = Self.track(thinned: 0.77)
            var intensity = thinned.intensity
            for frame in intensity.indices {
                let seconds = thinned.seconds(frame)
                intensity[frame] = seconds >= 24 && seconds < Self.back ? dipped : 0.85
            }
            return MomentFinder.Frames(
                level: thinned.level, low: thinned.low, intensity: intensity,
                onsetRate: thinned.onsetRate, bands: thinned.bands,
                frameSeconds: thinned.frameSeconds)
        }
        let jumped = Self.find(track(dipped: 0.55))
        #expect(jumped.map(\.seconds) == [Self.back], "\(jumped)")
        #expect(Self.find(track(dipped: 0.8)).isEmpty, "\(Self.find(track(dipped: 0.8)))")
    }
}
