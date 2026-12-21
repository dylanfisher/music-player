import Testing

@testable import Analysis
@testable import Choreography

/// Longer mingles (`MingleLength`, ADR 0495): the stretch drawn for each change, by the part.
@Suite(.largeStack) struct MingleLengthTests {
    static let calm = TrackCharacter.Traits(hardness: 0, pace: 0.3, drops: 0, calm: 1)
    static let hard = TrackCharacter.Traits(hardness: 1, pace: 0.8, drops: 0.5, calm: 0)

    /// The stretches drawn for changes 0 to 399 for a 1 s mingle in a part with `traits`.
    static func stretches(_ traits: TrackCharacter.Traits, lever: Float = 1) -> [Float] {
        (0..<400).map {
            MingleLength.stretched(1, lever: lever, traits: traits, seed: 7, change: $0, beat: 0.5)
        }
    }

    /// The draw spans its range on each kind of music, longer on calm music than on hard.
    @Test func theStretchSpansItsRangeAndIsLongerOnCalm() throws {
        let (calm, hard) = (Self.stretches(Self.calm), Self.stretches(Self.hard))
        for (drawn, range) in [(calm, MingleLength.soft), (hard, MingleLength.hard)] {
            let (low, high) = (try #require(drawn.min()), try #require(drawn.max()))
            #expect(low >= range.lowerBound && high <= range.upperBound, "\(low) to \(high)")
            let width = range.upperBound - range.lowerBound
            #expect(low < range.lowerBound + 0.1 * width && high > range.upperBound - 0.1 * width)
        }
        let mean = { (drawn: [Float]) in drawn.reduce(0, +) / Float(drawn.count) }
        #expect(mean(calm) > 2 * mean(hard), "\(mean(calm)) against \(mean(hard))")
    }

    /// At Longer Mingles 0 the length is the one given, for any change; a long one is cut to the
    /// longest, and one already past it is never cut.
    @Test func atZeroTheLengthIsAsGivenAndTheLongestCuts() {
        #expect(Self.stretches(Self.calm, lever: 0).allSatisfy { $0 == 1 })
        let long = MingleLength.stretched(
            100, lever: 1, traits: Self.calm, seed: 7, change: 3, beat: 0.5)
        #expect(long == MingleLength.longestSeconds)
        let past = MingleLength.stretched(
            300, lever: 1, traits: Self.calm, seed: 7, change: 3, beat: 0.5)
        #expect(past == 300)
    }

    /// The same change draws the same stretch, so the director's every ask between two
    /// changes agrees, and each change draws its own.
    @Test func aChangeDrawsTheSameStretch() {
        #expect(Self.stretches(Self.calm) == Self.stretches(Self.calm))
        #expect(Set(Self.stretches(Self.calm)).count > 300)
    }

    /// A phrase's change on a neutral track mingles longer than Mingle Length's bars at
    /// Longer Mingles 1, at least the hardest music's least stretch.
    @Test func aPhraseChangeMinglesLonger() throws {
        var base = LookMingleTests.base()
        base[.mingleLength] = 1
        var director = DirectorPhraseTests.director(LookMingleTests.map(calm: 0.5), at: 6)
        director.sinceLook = 200
        let changes = LookMingleTests.play(
            &director, from: 6, to: LookMingleTests.downbeat + 0.5, base: base)
        let change = try #require(changes.first, "no change")
        let mingle = try #require(change.mingle, "\(change)")
        let bars = try #require(change.values?.bars)
        let plain = bars * Float(4 * LookMingleTests.beat)
        #expect(mingle.length >= MingleLength.hard.lowerBound * plain - 0.01, "\(mingle)")
    }
}
