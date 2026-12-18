import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The build's release holding the build's peak through a stop before the drop (ADR 0355),
/// on scripted steps at 60 fps and beats of half a second.
@Suite(.largeStack) struct BuildReleaseTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// A build that rises to 0.8, then a stop of `stopBeats` with no rise, then the drop's
    /// burst: the throw the release starts with.
    static func thrown(afterAStopOf stopBeats: Float) -> Float {
        var release = BuildRelease()
        for frame in 0..<240 {
            release.hold(rise: 0.8 * Float(frame) / 239, dt: dt, beat: beat)
        }
        for _ in 0..<Int((stopBeats * beat / dt).rounded()) {
            release.hold(rise: 0, dt: dt, beat: beat)
        }
        release.start(gathered: 0)
        return release.gathered
    }

    /// A stop shorter than the hold keeps the peak for the drop to throw; one longer than the
    /// hold and its letting go throws nothing. Fails if `start` throws only the rise at the
    /// burst's frame (the short stop throws 0), or if the hold never lets go (the long stop
    /// throws the peak).
    @Test func aStopShorterThanTheHoldKeepsThePeakAndALongerOneLetsItGo() {
        let short = Self.thrown(afterAStopOf: BuildRelease.holdBeats - 1)
        let long = Self.thrown(afterAStopOf: BuildRelease.holdBeats + BuildRelease.letGoBeats + 1)
        #expect(abs(short - 0.8) < 0.01, "thrown \(short) after a stop of 3 beats")
        #expect(long < 0.01, "thrown \(long) after a stop of 6 beats")
    }

    /// The hold lets go eased: halfway through its letting go it is halfway down, and no frame
    /// drops it by more than a tenth. And the peak is spent at the drop: a second burst a beat
    /// after the throw ends throws only the rise. Fails if the letting go jumps, or if `start`
    /// leaves the held peak for the next burst.
    @Test func theHoldLetsGoEasedAndTheDropSpendsIt() {
        var release = BuildRelease()
        release.hold(rise: 0.6, dt: Self.dt, beat: Self.beat)
        var last = release.held
        let frames = Int(
            ((BuildRelease.holdBeats + BuildRelease.letGoBeats / 2) * Self.beat / Self.dt).rounded()
        )
        for _ in 0..<frames {
            release.hold(rise: 0, dt: Self.dt, beat: Self.beat)
            #expect(last - release.held < 0.1)
            last = release.held
        }
        #expect(abs(release.held - 0.3) < 0.02, "held \(release.held) halfway through letting go")
        release.start(gathered: 0)
        for _ in 0..<Int((BuildRelease.beats + 1) * Self.beat / Self.dt) {
            _ = release.step(dt: Self.dt, beat: Self.beat)
            release.hold(rise: 0, dt: Self.dt, beat: Self.beat)
        }
        release.start(gathered: 0.1)
        #expect(release.gathered == 0.1)
    }
}

extension BuildReleaseTests {
    /// The director's rise feeds the hold (ADR 0355): a lead-in's build that a stop ends three
    /// beats before the drop, whose rise falls to nothing in the stop, still leaves the drop's
    /// burst its peak to throw. Fails if `stepRise` no longer passes the rise to
    /// `BuildRelease.hold` (the throw is the stopped rise, near 0).
    @Test func theDirectorsRiseIsHeldThroughAStop() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        func step(build: Float, frames: Int) {
            for _ in 0..<frames {
                (director.leadIn.build.target, director.leadIn.build.value) = (build, build)
                director.stepRise(&direction, base: TuningValues(), dt: Self.dt, beat: Self.beat)
            }
        }
        step(build: 0.8, frames: 240)
        let peak = direction.rise
        step(build: 0, frames: Int((3 * Self.beat / Self.dt).rounded()))
        #expect(peak > 0.5 && direction.rise < 0.01, "a rise of \(peak), \(direction.rise) stopped")
        director.release.start(gathered: direction.rise)
        #expect(
            abs(director.release.gathered - peak) < 0.01,
            "thrown \(director.release.gathered) after a peak of \(peak)")
    }

    /// A build under a field takeover (ADR 0358): the rise shows at `Director.underField` of
    /// itself, the wound rise the haze winds up by is whole, and the drop throws the wound rise
    /// outward through the field. Fails if the field holds the whole rise (none shows), if the
    /// release starts from the rise as shown, or if it still gives way to the field (no throw).
    @Test func aBuildUnderAFieldShowsAndItsDropThrowsTheHaze() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        direction.field.weight = 1
        direction.burstShock = true
        for _ in 0..<240 {
            (director.leadIn.build.target, director.leadIn.build.value) = (0.8, 0.8)
            director.stepRise(&direction, base: TuningValues(), dt: Self.dt, beat: Self.beat)
        }
        let wound = director.wound.value
        #expect(wound > 0.5, "wound \(wound)")
        #expect(
            abs(direction.rise - Director.underField * wound) < 0.02,
            "a rise of \(direction.rise) under the field, wound \(wound)")
        director.release.start(gathered: director.wound.value)
        var most: Float = 0
        for _ in 0..<Int((BuildRelease.beats * Self.beat / Self.dt).rounded()) {
            director.stepRise(&direction, base: TuningValues(), dt: Self.dt, beat: Self.beat)
            most = max(most, direction.release)
        }
        #expect(most > 0.9 * wound, "a throw of \(most) after a wound rise of \(wound)")
    }
}
