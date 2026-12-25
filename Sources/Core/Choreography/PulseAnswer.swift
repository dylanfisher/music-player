import Analysis
import Foundation

/// Pulse Answer (ADR 0465, plan item 32): the flock answers the deep map's pulse stretches
/// (`DeepMap.pulses`) at the pulse's own rate. A sidechain, gate or tremolo swells the body
/// through the breath's force, which it takes over from the beat while it leads (rule 12): the
/// beat's breath fades out, and the pulse's fades in from the same rest. A wobble or a Reese
/// bass's beating swings the flow's strength, a force on each particle, so the flock sways
/// unevenly rather than as one sheet (rule 17). The camera doesn't move. Only the most
/// confident stretch over `leastConfidence` at the position answers; a new one waits for the
/// last to ease out. The answer's size is Pulse Answer times the pulse's depth, eased over
/// `easeSeconds` (rule 4). At Pulse Answer 0 nothing changes. Values in, values out.
struct PulseAnswer {
    /// The least confidence of a stretch that answers.
    static let leastConfidence: Float = 0.5
    /// The seconds the answer eases in and out over.
    static let easeSeconds: Float = 1
    /// How far a whole wobble swings the flow's strength, a share of it each way.
    static let flowSwing: Float = 0.5

    /// The share answering now, Pulse Answer eased toward the lead.
    private(set) var share: Float = 0
    /// The lead's phase, 0 up to 1 over its period.
    private(set) var phase: Double = 0
    /// The stretch leading, kept while its answer eases out.
    private(set) var lead: DeepMap.Pulse?

    /// The most confident stretch of `pulses` at `position` over `leastConfidence`, if any.
    static func leading(_ pulses: [DeepMap.Pulse], at position: Double) -> DeepMap.Pulse? {
        var best: DeepMap.Pulse?
        for pulse in pulses
        where pulse.startSeconds <= position && position < pulse.endSeconds
            && pulse.confidence >= leastConfidence && pulse.confidence > best?.confidence ?? 0
        {
            best = pulse
        }
        return best
    }

    /// How deep `pulse` answers, 0 to 1: whole from `PulseReader.sureDepthDB`.
    static func depth(_ pulse: DeepMap.Pulse) -> Float {
        min(max(pulse.depthDB / PulseReader.sureDepthDB, 0), 1)
    }

    /// Steps `dt` at the map's `position`, nil with no map, under Pulse Answer `lever`. A pulse
    /// locked to the beat takes its phase from a locked `clock`, so it lands on the beat;
    /// otherwise its phase runs at its own rate.
    mutating func step(
        _ pulses: [DeepMap.Pulse], at position: Double?, lever: Float, clock: BeatClock,
        dt: Float
    ) {
        let now = position.flatMap { Self.leading(pulses, at: $0) }
        if share == 0 { lead = now }
        let target: Float = now != nil && now == lead ? lever : 0
        share += (target - share) * SongCues.share(dt, Self.easeSeconds)
        if share < 1e-4 && target == 0 { share = 0 }
        guard let lead else { return }
        if let beats = lead.periodBeats, beats > 0, clock.isLocked {
            let counted = (Double(clock.beats) + Double(clock.phase)) / beats
            phase = counted - counted.rounded(.down)
        } else {
            phase += Double(dt) * lead.rateHz
            phase -= phase.rounded(.down)
        }
    }

    /// Answers on `direction`: the breath, given way by `open` as the beat's is, or the flow's
    /// strength, whose swing a low bass's `weight` deepens (`BassWeight`); and the share for the
    /// panel's marker.
    func apply(to direction: inout Direction, open: Float, weight: Float = 0) {
        direction.answers.x = share
        guard share > 0, let lead, lead.rateHz > 0 else { return }
        let depth = Self.depth(lead)
        switch lead.kind {
        case .sidechain, .gate, .tremolo:
            // Handed over at rest: the beat's breath shrinks to nothing over the first half of
            // the ease, and the pulse's grows from nothing over the second.
            if share < 0.5 {
                direction.breath.x *= 1 - 2 * share
            } else {
                direction.breath = SIMD4(
                    (2 * share - 1) * open, Float(phase), Float(1 / lead.rateHz), depth)
            }
        case .wobble, .beating:
            let swing =
                Self.flowSwing * share * depth * (1 + BassWeight.swing * weight)
                * Float(sin(2 * Double.pi * phase))
            direction.flowStrength = min(
                max(
                    direction.flowStrength * (1 + swing), Float(Tune.flowStrength.range.lowerBound)),
                Float(Tune.flowStrength.range.upperBound))
        }
    }
}

extension Director {
    /// Answers the analysis's readings on `direction` at the map's `position`, nil with none:
    /// the accents' lift (plan item 29), the section's rhythm (`RhythmAnswer`), before the
    /// pulse stretches, which take the breath from it (`PulseAnswer`), the acid
    /// line's filter against its course over the track (`AcidRise`), a synth swell (`SwellAnswer`), the part's reverb
    /// (`SpaceAnswer`), its distortion (`GritAnswer`), the chord's bend by the harmony's motion
    /// (`ArcAnswer`), a crash or
    /// cymbal swell (`CrashAnswer`), which reads the `live` features, before the director
    /// eases them, since a crash is judged on its onset, and the map's moments
    /// (`MomentAnswer`), the turns inside a section (`TurnAnswer`) and the instruments coming
    /// in (`EntranceAnswer`), and the snare's barrage (`SnareBarrage`) before the budget, which
    /// lets the snare lead it, and a delay's repeats (`EchoAnswer`) after it and the drums'
    /// verbs, since a repeat is its hit's own answer.
    @inline(never) mutating func stepAnswers(
        _ direction: inout Direction, _ features: LiveFeatures, _ live: LiveFeatures,
        at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        AccentLift(base, shown, bodyWhen.share).apply(to: &direction)
        stepRhythm(&direction, at: position, base: base, dt: dt)
        pulseAnswer.step(
            plan?.map.deep?.pulses ?? [], at: position,
            lever: answerBudget.lever(.pulse, .pulseAnswer, base),
            clock: clock, dt: dt)
        let open = pulseAnswer.share > 0 ? 1 - min(max(heldShare(direction), 0), 1) : 1
        pulseAnswer.apply(to: &direction, open: open, weight: bassWeight.value)
        stepNearBreath(&direction, gridded: position != nil, base, dt)
        stepBassWeight(&direction, at: position, base, dt)
        acidRise.step(
            features.synth, sweep: features.sweep,
            swept: position == nil ? nil : plan?.map.deep?.sweep,
            course: position == nil ? nil : plan?.map.deep?.acid, at: position ?? 0,
            barSeconds: Float(Director.barBeats) * clock.beatSeconds,
            lever: answerBudget.lever(.acid, .acidRise, base), dt: dt)
        synthSwell.step(
            features, lever: answerBudget.lever(.swell, .swellAnswer, base), acid: acidRise.rise,
            dt: dt)
        acidRise.apply(to: &direction, swell: synthSwell, seconds: trackSeconds)
        synthSwell.apply(
            to: &direction, giveWay: max(heldShare(direction), leadIn.build.value))
        stepLeadPart(&direction, features, at: position, base, dt)
        stepLineStrands(&direction, features, at: position, base, dt)
        spaceAnswer.step(
            plan?.map.deep, at: position, lever: base.float(.spaceAnswer),
            barSeconds: Float(Director.barBeats) * clock.beatSeconds, dt: dt)
        spaceAnswer.apply(to: &direction, share: wiring.old)
        stepGrit(&direction, at: position, base, dt)
        arcAnswer.apply(to: &direction, noise: 1 - gritAnswer.lead)
        stepWiring(&direction, isTapped: features.isTapped, base, dt)
        let cymbal = position.flatMap { at in plan?.map.sounds?.score(SoundLabels.cymbal, at: at) }
        // A crash is judged `judgeSeconds` after it strikes.
        let struck = position.map { $0 - Double(CymbalReading.judgeSeconds) }
        crashAnswer.step(
            live, prior: cymbal, opens: struck.map { plan?.isFirstBeat(at: $0) == true } ?? false,
            lever: answerBudget.lever(.crash, .crashAnswer, base), dt: dt)
        crashAnswer.apply(
            to: &direction, light: heardSnare.verbs.crashLight, build: leadIn.build.value)
        stepMoments(&direction, at: position, base: base, beat: clock.beatSeconds)
        stepTurns(&direction, at: position, base, dt)
        stepSceneShift(&direction, at: position, base, dt)
        stepEntrances(&direction, at: position, base, dt)
        stepBreaks(&direction, features, at: position, base, dt)
        stepEdgeHold(&direction, at: position, base, dt)
        stepEdgePatches(&direction, features, at: position, base, dt)
        stepCellSplit(&direction, at: position, base, dt)
        stepCannon(&direction, features, at: position, base, dt)
        stepSwimmerShowing(&direction, at: position, base, dt)
        stepHardForms(&direction, at: position, base, dt)
        stepIkebana(&direction, at: position, base, dt)
        stepCameraSubject(&direction, at: position, base, dt)
        stepEscapeStrands(&direction, at: position, base, dt)
        stepLargerWorld(&direction, at: position, base, dt)
        stepRiftPunches(&direction, base, dt)
        stepNoteChain(&direction, base, dt)
        stepPigments(&direction, at: position, base, dt)
        stepSnareBarrage(&direction, features, at: position, base, dt)
        stepBudget(&direction, at: position, base, dt)
        stepDrumVerbs(&direction, dt)
        flashDrums(&direction, base)
        stepImpacts(&direction, features, live, at: position, base, dt)
        stepDetonation(&direction, features, at: position, base, dt)
        stepBassNotes(&direction, features, at: position, base, dt)
        stepMomentum(&direction, base, dt)
        stepSwellSound(&direction, live, base, dt)
        stepShapeMemory(&direction, base, dt)
        stepEchoes(&direction)
        stepTracerShowing(&direction, base, dt)
        stepLoudLead(&direction, features, at: position, base, dt)
        stepLocalTime(&direction, features, at: position, base, dt)
    }
}
