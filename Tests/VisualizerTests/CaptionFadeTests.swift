import Testing

@testable import Choreography
@testable import Visualizer

/// The audition's label in the window (ADR 0449): its time on screen and its fade, on a clock
/// the test gives.
struct CaptionFadeTests {
    static let first = LookCaption(lines: ["Lattice · Ember · Orbit", "roll 1 · minor: …"])
    static let second = LookCaption(lines: ["Helix · Ember · Orbit", "roll 2 · major: …"])

    /// Whole for three seconds after a key, then gone over half a second, and whole again for
    /// three from the next key. Fails if the label never fades, or a key while it shows
    /// doesn't start its time over.
    @Test func aLabelShowsForItsTimeThenFades() {
        var fade = CaptionFade()
        #expect(fade.opacity(at: 5) == 0)
        fade.show(Self.first, at: 10)
        #expect(fade.opacity(at: 10) == 1)
        #expect(fade.opacity(at: 10 + CaptionFade.seconds - 0.01) == 1)
        let halfway = fade.opacity(at: 10 + CaptionFade.seconds + CaptionFade.fadeSeconds / 2)
        #expect(abs(halfway - 0.5) < 1e-9)
        #expect(fade.opacity(at: 10 + CaptionFade.seconds + CaptionFade.fadeSeconds) == 0)
        #expect(fade.opacity(at: 60) == 0)
        fade.show(Self.second, at: 12)
        #expect(fade.caption == Self.second)
        #expect(fade.opacity(at: 12 + CaptionFade.seconds - 0.01) == 1)
    }
}
