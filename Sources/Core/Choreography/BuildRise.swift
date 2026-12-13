extension Director {
    /// The build's rise on `direction` (ADR 0325): Build Rise times how far into a build the
    /// flock is, the director's own build or the lead-in's from a drop reading, whichever is
    /// more, so it grows bar by bar toward the drop. Times one less the
    /// calm, so a long "build" on a calm track does next to nothing (rule 6), and given way to
    /// what holds the flock, so a drop's move lets it go at the hit. It eases in over a beat,
    /// so a build or a hold that jumps moves it smoothly (rule 4), and out over the lead-in's
    /// release, so the drop lets it go at the hit.
    mutating func stepRise(_ direction: inout Direction, base: TuningValues, dt: Float, beat: Float)
    {
        let built = max(build.value, leadIn.build.value)
        let open = 1 - min(max(heldShare(direction), 0), 1)
        rise.target = base.float(.buildRise) * built * (1 - shown.calm) * open
        let beats = rise.target > rise.value ? 1 : DropLeadIn.releaseBeats
        rise.step(SongCues.share(dt, beats * beat))
        direction.rise = rise.value
    }
}
