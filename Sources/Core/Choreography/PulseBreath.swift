extension Director {
    /// The beats the breath eases in and out over as the clock locks or a kick is heard.
    static let breathBeats: Float = 2

    /// The pulse's breath on `direction` (ADR 0327): Pulse Breath while the beat clock is
    /// locked and no kick is heard, eased over `breathBeats` (rule 4), given way to what holds
    /// the flock, with the breath's phase and the clock's beat (`breath`). Where kicks are
    /// heard their own pushes carry the beat, so the breath adds nothing to a thump.
    mutating func stepBreath(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        breathing.target = clock.isLocked && !isIdle && !heardKick.hearing ? 1 : 0
        breathing.step(SongCues.share(dt, Self.breathBeats * beat))
        let open = 1 - min(max(heldShare(direction), 0), 1)
        direction.breath = Self.breath(base.float(.pulseBreath) * breathing.value * open, clock)
    }

    /// The breath of `size` on `clock` (ADR 0380): one breath a beat, but on a clock that
    /// counts fast, folded as the camera's patterns are (`CameraPattern.Count.stride`), so a
    /// beat under 0.4 s takes one breath over 2 of them; a swell and settle on each beat of a
    /// 180 BPM clock flickered. z stays the clock's own beat, which sets the swell's depth, so
    /// the fold makes it slower but no larger.
    static func breath(_ size: Float, _ clock: BeatClock) -> SIMD3<Float> {
        let stride = CameraPattern.Count.stride(clock.beatSeconds)
        let phase = (Float(clock.beats % stride) + clock.phase) / Float(stride)
        return SIMD3(size, phase, clock.beatSeconds)
    }
}
