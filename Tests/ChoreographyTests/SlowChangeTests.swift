import Testing

@testable import Analysis
@testable import Choreography

/// Bursts that blend their new look in, and gentle tracks (ADR 0552).
@Suite struct SlowChangeTests {
    /// Most bursts mingle, more on a gentle track, and none at Long Blend 0.
    @Test func mostBurstsMingle() {
        func share(_ gentle: Float, _ lever: Float) -> Float {
            let all = (0..<2000).filter {
                SlowChange.mingles(gentle: gentle, lever: lever, seed: 3, beats: $0)
            }
            return Float(all.count) / 2000
        }
        #expect((0.5...0.6).contains(share(0, 0.5)) && (0.9...1).contains(share(1, 0.5)))
        #expect(share(1, 0) == 0)
    }

    /// On a slow, calm track what takes the shape apart gets seldom; on a hard one it is as before.
    @Test func aGentleTrackKeepsItsShape() {
        var traits = TrackCharacter.Traits(hardness: 0.8, pace: 0.18, drops: 1, calm: 0.58)
        let slow = SlowChange.gentle(traits)
        (traits.pace, traits.calm) = (0.5, 0.2)
        #expect(slow > 0.7 && SlowChange.gentle(traits) == 0)
        for verb in [DropVerbs.Verb.shatter, .squeeze, .cut, .chain, .strobe] {
            let hard = DropVerbs.weight(verb, DropVerbs.Moment(size: 0.8))
            #expect(DropVerbs.weight(verb, DropVerbs.Moment(size: 0.8, gentle: slow)) < 0.4 * hard)
        }
    }
}
