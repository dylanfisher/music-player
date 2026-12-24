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

    /// Boundaries blend their new look in too, a hard track's likelier than its bursts; and a move of
    /// the camera is seldomer on a drop that changes the look (ADR 0553).
    @Test func boundariesAssemble() {
        let hard = (0..<2000).filter {
            SlowChange.mingles(
                gentle: 0, lever: 0.5, seed: 3, beats: $0, least: SlowChange.boundaryLeast.chance)
        }
        #expect((1400...1600).contains(hard.count))
        var moment = DropActs.Moment(size: 0.8, spread: 0.5, calm: 0)
        let before = DropActs.weight(.plunge, with: .turn, moment)
        moment.steady = SlowChange.steadies.changing
        #expect(DropActs.weight(.plunge, with: .turn, moment) < 0.4 * before)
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
