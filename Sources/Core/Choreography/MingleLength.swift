/// How much longer a mingle runs than Mingle Length's bars (ADR 0495), drawn for each change
/// from the track's seed and the count of changes so far, so the draw leaves the director's
/// own draws as they were and holds between changes, where the calm drift's due time reads
/// it. The forms change slowly while the light, the drums and the camera carry the energy.
enum MingleLength {
    /// The stretch's range at Longer Mingles 1, on the hardest music and on the softest.
    static let hard: ClosedRange<Float> = 1.5...3
    static let soft: ClosedRange<Float> = 4...8
    /// The longest a stretched mingle runs, in bars and in seconds; never shorter than the
    /// mingle it stretched.
    static let longestBars: Float = 64
    static let longestSeconds: Float = 120
    private static let salt: UInt32 = 0x0495_1E4C

    /// How soft a part is for the stretch, 0 to 1: half how far it is from cutting on phrases,
    /// half its calm.
    static func softness(_ traits: TrackCharacter.Traits) -> Float {
        let cuts = TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts)
        return 0.5 * (1 - cuts) + 0.5 * min(max(traits.calm, 0), 1)
    }

    /// `seconds`, a mingle's length at Mingle Length, stretched for the change after `change`
    /// changes of the track seeded `seed` in a part with `traits`, at Longer Mingles `lever`,
    /// with a beat of `beat` seconds. At 0, `seconds` as given.
    static func stretched(
        _ seconds: Float, lever: Float, traits: TrackCharacter.Traits, seed: UInt32, change: Int,
        beat: Float
    ) -> Float {
        guard lever > 0 else { return seconds }
        var random = SeededRandom(
            seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: change) &* 0x9E37_79B9))
        let soft = softness(traits)
        let low = hard.lowerBound + (Self.soft.lowerBound - hard.lowerBound) * soft
        let high = hard.upperBound + (Self.soft.upperBound - hard.upperBound) * soft
        let stretch = 1 + lever * (low + random.next() * (high - low) - 1)
        let longest = min(longestBars * Float(Director.barBeats) * beat, longestSeconds)
        return max(seconds, min(seconds * stretch, longest))
    }
}
