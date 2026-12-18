/// A longer blend of looks now and then (item 23's round 4). The owner, on Plastikman's
/// "Spastik 2006" at 0:07, a change into the vortex: "that transition was really nice and i
/// wish it was longer transitioning and blending scenes". Long Blend is the chance, at its
/// most, that a change of look the director makes on its own (a section's, a share's, a calm
/// look's drift) eases over 4 to 8 bars, 10 to 24 s, in place of its own
/// length: more often on calm music and in a track's opening. The draw is made from the beat
/// count alone, so it leaves the director's draws as they were. A new track's first look and
/// a change that ends a running mingle keep their length: each comes in from a picture the
/// viewer should leave at once. 0 never takes it.
enum LookBlend {
    static let bars: ClosedRange<Float> = 4...8
    static let seconds: ClosedRange<Float> = 10...24
    /// The opening, in seconds into the track, where the chance doubles.
    static let openingSeconds: Float = 45
    static let reasons: Set<LookDirector.Reason> = [.section, .share, .drift]

    /// The chance a change takes the long blend at Long Blend `lever`, on music this calm,
    /// `trackSeconds` into the track.
    static func chance(lever: Float, calm: Float, trackSeconds: Float) -> Float {
        let opening: Float = trackSeconds < openingSeconds ? 2 : 1
        return min(lever * (0.35 + 0.65 * min(max(calm, 0), 1)) * opening, 1)
    }

    /// `seconds`, or the long blend's length where the draw for beat `beats` takes it, for a
    /// change for `reason` that doesn't mingle, with a beat of `beat` seconds.
    static func lengthened(
        _ seconds: Float, reason: LookDirector.Reason, mingle: Bool, lever: Float, calm: Float,
        trackSeconds: Float, beat: Float, beats: Int
    ) -> Float {
        guard lever > 0, !mingle, reasons.contains(reason) else { return seconds }
        var random = SeededRandom(seed: UInt32(truncatingIfNeeded: beats) &* 0x9E37_79B9 ^ 0xB1E4)
        guard random.next() < chance(lever: lever, calm: calm, trackSeconds: trackSeconds)
        else { return seconds }
        let bars =
            Self.bars.lowerBound + random.next() * (Self.bars.upperBound - Self.bars.lowerBound)
        let long = min(
            max(bars * Float(Director.barBeats) * beat, Self.seconds.lowerBound),
            Self.seconds.upperBound)
        return max(seconds, long)
    }
}
