extension Director {
    /// The beats the breath eases in and out over as the clock locks or a kick is heard.
    static let breathBeats: Float = 2
    /// The intensity under which the breath gives way on the map's grid, all of it at 0 (ADR
    /// 0412): the grid keeps the clock locked through a breakdown with no music, where a swell
    /// on each beat follows nothing. Calm tracks, about 0.5 to 0.7, keep it whole. The live
    /// clock needs low onsets to stay locked, so off the grid the breath isn't scaled: with no
    /// range to measure against, a steady quiet track reads an intensity near 0.
    static let breathMusic: ClosedRange<Float> = 0...0.15

    /// The pulse's breath on `direction` (ADR 0327): Pulse Breath while the beat clock is
    /// locked and no kick is heard, eased over `breathBeats` (rule 4), given way to what holds
    /// the flock and, `gridded`, to a lack of music (`breathMusic`), with the breath's phase and
    /// the clock's beat (`breath`). Where kicks are heard their own pushes carry the beat, so the
    /// breath adds nothing to a thump.
    mutating func stepBreath(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float, gridded: Bool
    ) {
        let music = gridded ? TrackCharacter.smooth(intensity.value, Self.breathMusic) : 1
        pulsePeriod.breathing.target = clock.isLocked && !isIdle && !heardKick.hearing ? music : 0
        pulsePeriod.breathing.step(SongCues.share(dt, Self.breathBeats * beat))
        let open = 1 - min(max(heldShare(direction), 0), 1)
        stepPulsePeriod(base: base)
        direction.pulsePeriod = pulsePeriod.period
        let size = base.float(.pulseBreath) * pulsePeriod.breathing.value * open
        direction.breath = Self.breath(size, clock, period: pulsePeriod.period)
    }

    /// The breath of `size` on `clock` over the pulse's `period` in beats (ADR 0429): one
    /// breath a period, its phase the clock's count, so it starts on a bar line or a phrase's.
    /// On a clock that counts fast the period is at least the fold the camera's patterns take
    /// (`CameraPattern.Count.stride`, ADR 0380), so a beat under 0.4 s takes one breath over 2
    /// of them at least; a swell and settle on each beat of a 180 BPM clock flickered. z stays
    /// the clock's own beat, which sets the swell's depth, so the fold makes it slower but no
    /// larger, and w is the period's depth against the fold (`PulsePeriod.depth`), so a longer
    /// period swells less as well as slower.
    static func breath(_ size: Float, _ clock: BeatClock, period: Int = 1) -> SIMD4<Float> {
        let fold = CameraPattern.Count.stride(clock.beatSeconds)
        let stride = max(period, fold)
        let phase = (Float(clock.beats % stride) + clock.phase) / Float(stride)
        return SIMD4(size, phase, clock.beatSeconds, PulsePeriod.depth(stride, floor: fold))
    }
}
