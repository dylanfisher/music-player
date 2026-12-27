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
    /// How the snares throw on the look the director holds (ADR 0430), kept here so the
    /// director's own state stays as it was.
    var spray = SnareSpray()
    /// The look's swimmers (ADR 0433), whose shoot-offs answer the kicks and snares, kept here
    /// for the same reason.
    var swimmers = Swimmers()
    /// Who the snare's throw takes on a look with swimmers (ADR 0440).
    var target = SnareTarget()
    /// How much of the body the snare's throw takes on the look (ADR 0442).
    var parts = SnareParts()
    /// How the kick travels through the body (ADR 0445).
    var travel = HitTravel()
    /// The flash that travels (ADR 0460).
    var flash = FlashTravel()
    /// Speed Spread's swing to its top (ADR 0464), kept here so the director's own state
    /// stays as it was.
    var spreadReach = SpreadReach()
    /// The toms and claps (ADR 0475), kept here for the same reason.
    var tomClap = TomClapAnswer()
    /// Each drum's verb (ADR 0487), kept here for the same reason.
    var verbs = DrumVerbs()
    /// The barrage of comets at a peak (ADR 0501), kept here for the same reason.
    var barrage = SnareBarrage()
    /// The snares of a punchy passage (`SteadySnare`), kept here for the same reason.
    var steady = SteadySnare()
    /// What each drum heard is in its figure (`HitFigures`), kept here for the same reason.
    var figure = FigureAnswer()
    /// The repeats of a delay (ADR 0506), kept here for the same reason.
    var echo = EchoAnswer()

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
    /// takeover, a macro-event, a field or a drop's move as the lead-in is. The sweep's way,
    /// size and spread follow the look's spray (ADR 0430). The sparkle is sized by how busy
    /// the hats are against the track's own busiest (`HeardHat.size`). The kick's forces are lifted after
    /// a drop. Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepDrumWaves(
        _ direction: inout Direction, kickFires: Bool, features: LiveFeatures, beat: Float,
        dt: Float, base: TuningValues
    ) {
        stepBigHits(features, base, dt)
        startDrums(&direction, features, base, dt)
        stepLoneKick(
            &direction, kickFires: kickFires, features: features, beat: beat, dt: dt, base: base)
        stepDrumPresence(&direction, features: features, beat: beat, dt: dt, base: base)
        let returned = answerBassReturn(&direction, base: base, beat: beat)
        liftAfterDrop(&direction)
        stepSwimmers(&direction, base: base, dt: dt)
        direction.tracers = Tracers.share(lever: base.float(.tracers), pace: shown.pace)
        let giveWay = heldShare(direction)
        let calmed = isCalmed(direction, beats: CameraCuts.afterBurstBeats, beat: beat)
        let kickCalmed = isCalmed(direction, beats: afterDrop.waveCalmBeats, beat: beat)
        let kickSize = KickWave.size(
            strength: base.float(.kickWave), kick: direction.kick, giveWay: giveWay)
        direction.kickWave = (kickFires || returned) && !kickCalmed ? kickSize : 0
        if dropMoves.verbs.isStrobing {
            heardKick.drain.giveWay(to: &direction.strobeDrain)
        }
        direction.lightDrain = heardKick.drain.step(
            struck: direction.kickWave > 0 && !dropMoves.verbs.isStrobing,
            depth: LightDrain.depth(
                kick: direction.kick * (1 - giveWay), lead: heardKick.brutal.lead,
                hardness: shown.hardness, calm: shown.calm),
            lever: base.float(.lightDrain), seed: trackSeed, beat: beat, dt: dt)
        stepHitTravel(&direction, beat: beat, base: base)
        stepSelfHold(&direction, base: base)
        stepPopulations(&direction, base: base)
        let drums = heardSnare.echo.hear(
            features.isTapped ? features.echo : .none,
            drums: features.isTapped ? features.drums : .none, lever: base.float(.echoAnswer),
            dt: dt)
        heardSnare.spray.follow(seed: trackSeed, changes: looks.changes)
        direction.snareSpray = heardSnare.spray.draw
        heardSnare.target.follow(seed: trackSeed, changes: looks.changes)
        heardSnare.parts.follow(seed: trackSeed, changes: looks.changes)
        direction.snarePart = heardSnare.parts.part(
            level: max(intensity.value, DrumPresence.snareLevel * drumsLeading(base)),
            lever: base.float(.snareParts))
        let sense = heardSnare.step(drums: drums, dt: dt)
        heardSnare.tomClap.step(
            drums, lever: answerBudget.lever(.tomClap, .tomClapAnswer, base),
            run: heardSnare.figure.run, dt: dt)
        let snareSize =
            KickWave.size(
                strength: base.float(.snareTwist), kick: direction.kick, giveWay: giveWay)
            * max(heardSnare.spray.scale, DrumPresence.snareScale * drumsLeading(base))
        direction.snareTwist = 0
        if let sense, !calmed, !heardSnare.tomClap.hushesSnare {
            let thrown = heardSnare.spray.next(sense: sense, at: loopHit(base))
            (direction.snareTwist, direction.snareWay) = (thrown.sign * snareSize, thrown.way)
        }
        let hat = heardHat.step(drums: drums, dt: dt)
        let hatSize = heardHat.size(
            features.accents, course: wasPlanning ? plan?.map.deep?.hats : nil,
            bar: Float(Self.barBeats) * beat, dt: dt)
        direction.hatSparkle =
            hat && !calmed
            ? hatSize
                * KickWave.size(
                    strength: base.float(.hatSparkle), kick: direction.kick, giveWay: giveWay)
            : 0
        direction.hatSparkleLight = HeardHat.share(
            hardCut: TrackCharacter.smooth(shown.hardness, LookDirector.hardCuts))
        let snared = direction.snareTwist != 0
        stepFlash(&direction, snared: snared, giveWay: giveWay, dt: dt, base: base)
        (heardSnare.steady.sense, heardSnare.steady.part) = (sense, direction.snarePart)
        heardSnare.tomClap.apply(
            to: &direction,
            snareSize: KickWave.size(strength: base.float(.snareTwist), kick: 1, giveWay: giveWay)
                * heardSnare.spray.scale, calmed: calmed)
        hearDrums(
            direction, snared: snared, tomClapped: !snared && direction.snareTwist != 0,
            giveWay: giveWay, dt: dt, base: base)
        shootSwimmers(&direction, hit: (kickFires && !kickCalmed) || (sense != nil && !calmed))
    }

    /// The share of the flock a takeover, a macro-event, a field or a drop's move holds, which
    /// the beat's forces give way to, the field's weight counted at `field` of itself.
    func heldShare(_ direction: Direction, field: Float = 1) -> Float {
        max(
            direction.look.shape.takeover, direction.macro.weight,
            direction.field.weight * field, dropMoves.closing)
    }
}
