import Analysis

/// Scenes that turn into each other, and gentle tracks (ADR 0552). The owner, on Untitled60: "in
/// general, across all looks in most tracks, i want to prefer an organic and emergent change
/// between scenes, and represent big shifts in the track in other ways, rather than just quickly
/// changing scenes". A burst mostly mingles its new look in over bars, while its light, color and
/// push answer the moment; on harder, faster tracks more of them still change it at once. Values
/// in, values out.
enum SlowChange {
    /// The chance a burst's change of look mingles, on the hardest, fastest track and on a gentle
    /// one, and the bars it takes at most there.
    static let chances: ClosedRange<Float> = 0.55...0.95
    static let bars: ClosedRange<Float> = 4...12
    /// The calm and the pace a track is gentle from and to.
    static let calms: ClosedRange<Float> = 0.35...0.65
    static let paces: ClosedRange<Float> = 0.15...0.35
    /// How much less likely what takes the shape apart is on a gentle track, and how much less a
    /// swell's burst throws there.
    static let spares: Float = 0.9
    static let softens: Float = 0.45
    /// The seconds a drop's change of color takes on a gentle track.
    static let recolorSeconds: Float = 6
    private static let salt: UInt32 = 0x0552_510C

    /// How gentle a track is, 0 to 1: calm and slow, by even halves.
    static func gentle(_ traits: TrackCharacter.Traits) -> Float {
        0.5 * TrackCharacter.smooth(traits.calm, calms)
            + 0.5 * (1 - TrackCharacter.smooth(traits.pace, paces))
    }

    /// Whether the burst on `beats` in the track of `seed` mingles its new look in, at Long Blend
    /// `lever`, whose middle is whole.
    static func mingles(gentle: Float, lever: Float, seed: UInt32, beats: Int) -> Bool {
        var random = SeededRandom(
            seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: beats) &* 0x9E37_79B9))
        let chance = chances.lowerBound + (chances.upperBound - chances.lowerBound) * gentle
        return random.next() < chance * min(2 * lever, 1)
    }
}

extension Director {
    /// How gentle the track playing is (`SlowChange.gentle`).
    var gentle: Float { SlowChange.gentle(character.traits) }

    /// A burst's change of look: mingled in over bars, or over `seconds` where the draw changes it
    /// at once or no mingle may run. Returns whether the look changed.
    @discardableResult @inline(never) mutating func changeForBurst(
        over seconds: Float, base: TuningValues, hidden: Bool = false, takeover: Bool? = nil
    ) -> Bool {
        let bar = Float(Self.barBeats) * clock.beatSeconds
        let span = SlowChange.bars
        let most = (span.lowerBound + (span.upperBound - span.lowerBound) * gentle) * bar
        let mingle =
            SlowChange.mingles(
                gentle: gentle, lever: base.float(.lookBlend), seed: trackSeed,
                beats: clock.beats)
            ? mingleSeconds(hardCut: 0, beat: clock.beatSeconds, base: base) : nil
        return changeLook(
            .burst, over: mingle.map { min($0, most) } ?? seconds, base: base,
            takeover: mingle == nil ? takeover : false, hidden: hidden, mingle: mingle != nil)
    }
}
