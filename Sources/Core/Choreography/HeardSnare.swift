import Analysis

/// Whether a snare sounded this step, as the drums tracker hears it (ADR 0296): the one source
/// the snare's sweep answers. Only a snare the tracker is sure of counts, never a grid beat or a
/// mid onset alone, since a voice or a guitar rises in the mids too. Each heard snare sweeps the
/// other way from the last, so a backbeat snaps the flock up and then down.
struct HeardSnare {
    /// A snare within this of the last is the same one read again: a frame with no new samples
    /// still holds the last call's hits. The tracker's own wait between snares.
    static let refractorySeconds = Float(DrumTracker.refractorySeconds)

    private var sinceSnare = Float.infinity
    private var sense: Float = -1

    /// The sense of the sweep a snare in `drums` starts, 1 or -1, nil for no snare heard.
    mutating func step(drums: DrumReading, dt: Float) -> Float? {
        if dt > 0 { sinceSnare += dt }
        guard drums.snare > 0, drums.snareConfidence >= DrumReading.heard,
            sinceSnare >= Self.refractorySeconds
        else { return nil }
        sinceSnare = 0
        sense = -sense
        return sense
    }
}

extension Director {
    /// The kick's wave, the snare's sweep and the hat's sparkle on `direction`, after every stage that can hold the
    /// flock: none within `CameraCuts.afterBurstBeats` of a burst or comet (rule 8), the kick's
    /// wave none within `AfterDrop.waveBeats` of a drop's burst (ADR 0413), and given way to a
    /// takeover, a macro-event, a field or a drop's move as the lead-in is. The sweep is signed
    /// by its sense. The kick's forces are lifted after a drop. Out of line, so `step`'s frame
    /// stays small.
    @inline(never)
    mutating func stepDrumWaves(
        _ direction: inout Direction, kickFires: Bool, features: LiveFeatures, beat: Float,
        dt: Float, base: TuningValues
    ) {
        liftAfterDrop(&direction)
        let giveWay = heldShare(direction)
        let event = direction.burst > 0 || direction.comet > 0
        let calmed = event || sinceBurst < CameraCuts.afterBurstBeats * beat
        let kickCalmed = event || sinceBurst < afterDrop.waveCalmBeats * beat
        let kickSize = KickWave.size(
            strength: base.float(.kickWave), kick: direction.kick, giveWay: giveWay)
        direction.kickWave = kickFires && !kickCalmed ? kickSize : 0
        let drums = features.isTapped ? features.drums : .none
        let sense = heardSnare.step(drums: drums, dt: dt)
        let snareSize = KickWave.size(
            strength: base.float(.snareTwist), kick: direction.kick, giveWay: giveWay)
        direction.snareTwist = sense.map { calmed ? 0 : $0 * snareSize } ?? 0
        let hat = heardHat.step(drums: drums, dt: dt)
        direction.hatSparkle =
            hat && !calmed
            ? KickWave.size(
                strength: base.float(.hatSparkle), kick: direction.kick, giveWay: giveWay)
            : 0
        direction.hatSparkleLight = HeardHat.share(
            hardCut: TrackCharacter.smooth(shown.hardness, LookDirector.hardCuts))
    }

    /// The share of the flock a takeover, a macro-event, a field or a drop's move holds, which
    /// the beat's forces give way to, the field's weight counted at `field` of itself.
    func heldShare(_ direction: Direction, field: Float = 1) -> Float {
        max(
            direction.look.shape.takeover, direction.macro.weight,
            direction.field.weight * field, dropMoves.closing)
    }
}
