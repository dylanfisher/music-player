extension Director {
    /// The beats the breath eases in and out over as the clock locks or a kick is heard.
    static let breathBeats: Float = 2

    /// The pulse's breath on `direction` (ADR 0327): Pulse Breath while the beat clock is
    /// locked and no kick is heard, eased over `breathBeats` (rule 4), given way to what holds
    /// the flock, with the clock's phase and beat. Where kicks are heard their own pushes carry
    /// the beat, so the breath adds nothing to a thump.
    mutating func stepBreath(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        breathing.target = clock.isLocked && !isIdle && !heardKick.hearing ? 1 : 0
        breathing.step(SongCues.share(dt, Self.breathBeats * beat))
        let open = 1 - min(max(heldShare(direction), 0), 1)
        direction.breath = SIMD3(
            base.float(.pulseBreath) * breathing.value * open, clock.phase, clock.beatSeconds)
    }
}
