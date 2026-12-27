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
/// `easeSeconds` (rule 4), and a swell's times how much of the mix pulses (`breadth`). A quick pulse also swells small lumps near the body's middle
/// (`Direction.pulseLumps`), on every second pulse or slower, so each has time to come out and
/// ease back. At Pulse Answer 0 nothing changes. Values in, values out.
struct PulseAnswer {
    /// The least confidence of a stretch that answers.
    static let leastConfidence: Float = 0.5
    /// The seconds the answer eases in and out over.
    static let easeSeconds: Float = 1
    /// How far a whole wobble swings the flow's strength, a share of it each way.
    static let flowSwing: Float = 0.5
    /// The least of its size the budget of answers leaves a sure, whole-depth swelling pulse,
    /// and the confidence over which it is that sure: what runs through a track is no passing
    /// answer.
    static let budgetShare: Float = 0.7
    static let sure: ClosedRange<Float> = 0.5...0.8
    /// How hard and how fast the music has to be for that and for the lumps.
    static let hards: ClosedRange<Float> = 0.1...0.3
    static let paces: ClosedRange<Float> = 0.2...0.5
    /// The seconds of a pulse under which the lumps fade: a quicker one is heard as a roughness.
    static let quickest: ClosedRange<Float> = 0.12...0.22
    /// The band groups that pulse together in a mix that pumps, the bass counting as two: few
    /// pulses reach all four.
    static let wholeMix: Float = 3
    /// The share of its swell one band group alone keeps: a gate on the hats is still plainly seen.
    static let narrow: Float = 0.7

    /// The share answering now, Pulse Answer eased toward the lead: the answer's size.
    private(set) var share: Float = 0
    /// How far the lead has the breath, 0 to 1, whatever its size: a held-back pulse still
    /// takes it over whole.
    private(set) var handed: Float = 0
    /// The lead's phase, 0 up to 1 over its period.
    private(set) var phase: Double = 0
    /// The lead's pulses so far, or on a locked beat the clock's.
    private var count = 0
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

    /// How much of the mix `pulse` is in, `narrow` to 1: a gate on the hats alone swells the
    /// body less than one on the lows, the mids and the highs.
    static func breadth(_ pulse: DeepMap.Pulse) -> Float {
        let bass = pulse.groups & 1
        let more = (Float(pulse.groups.nonzeroBitCount + bass) - 1) / (wholeMix - 1)
        return narrow + (1 - narrow) * min(max(more, 0), 1)
    }

    /// How far music of `character` takes a pulse's lumps, 0 for calm, soft or slow music.
    static func drives(_ character: TrackCharacter.Traits) -> Float {
        TrackCharacter.smooth(character.hardness, hards) * (1 - character.calm)
            * TrackCharacter.smooth(character.pace, paces)
    }

    /// The least share of its size the budget leaves the pulse leading now in music that
    /// `drives` it: 0 for a wobble, which swings the whole flow.
    func kept(drives: Float) -> Float {
        guard let lead, lead.kind.swells else { return 0 }
        return Self.budgetShare * drives * Self.depth(lead)
            * TrackCharacter.smooth(lead.confidence, Self.sure)
    }

    /// Whether what leads is the bass's own movement, a wobble or a Reese's beating.
    var isBass: Bool { lead?.kind == .wobble || lead?.kind == .beating }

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
        handed += ((target > 0 ? 1 : 0) - handed) * SongCues.share(dt, Self.easeSeconds)
        if share < 1e-4 && target == 0 { (share, handed) = (0, 0) }
        guard let lead else { return }
        if let beats = lead.periodBeats, beats > 0, clock.isLocked {
            let counted = (Double(clock.beats) + Double(clock.phase)) / beats
            phase = counted - counted.rounded(.down)
            count = Int(counted)
        } else {
            phase += Double(dt) * lead.rateHz
            count += Int(phase)
            phase -= phase.rounded(.down)
        }
    }

    /// Answers on `direction`: the breath, given way by `open` as the beat's is, or the flow's
    /// strength, whose swing a low bass's `weight` deepens (`BassWeight`); the lumps as far as
    /// the music `drives` them; and the share for the panel's marker.
    func apply(to direction: inout Direction, open: Float, weight: Float = 0, drives: Float = 0) {
        direction.answers.x = share
        guard share > 0, let lead, lead.rateHz > 0 else { return }
        let depth = Self.depth(lead)
        switch lead.kind {
        case .sidechain, .gate, .tremolo:
            // Handed over at rest: the beat's breath shrinks to nothing over the first half of
            // the ease, and the pulse's grows from nothing over the second.
            if handed < 0.5 {
                direction.breath.x *= 1 - 2 * handed
            } else {
                let period = Float(1 / lead.rateHz)
                let size = (2 * handed - 1) * share * open * Self.breadth(lead)
                direction.breath = SIMD4(size, Float(phase), period, depth)
                let lumps = size * depth * drives * TrackCharacter.smooth(period, Self.quickest)
                let stride = CameraPattern.Count.stride(period)
                let along = (Float(count % stride) + Float(phase)) / Float(stride)
                direction.pulseLumps = lumps > 0 ? SIMD2(lumps, along) : .zero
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

extension DeepMap.Pulse.Kind {
    /// Whether the pulse swells the body, rather than swinging the flow.
    fileprivate var swells: Bool {
        switch self {
        case .sidechain, .gate, .tremolo: true
        case .wobble, .beating: false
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
        let drives = PulseAnswer.drives(shown)
        let kept = pulseAnswer.kept(drives: drives) * (1 - answerBudget.quiet.hold)
        pulseAnswer.step(
            plan?.map.deep?.pulses ?? [], at: position,
            lever: base.float(.pulseAnswer)
                * max(answerBudget.share(.pulse), kept, pulseAnswer.isBass ? bassLead.leading : 0),
            clock: clock, dt: dt)
        let open = pulseAnswer.share > 0 ? 1 - min(max(heldShare(direction), 0), 1) : 1
        pulseAnswer.apply(to: &direction, open: open, weight: bassWeight.value, drives: drives)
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
        acidRise.apply(
            to: &direction, swell: synthSwell, seconds: trackSeconds, hueFree: 1 - partLeads.hue)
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
        quietDrums(&direction)
        stepBudget(&direction, at: position, base, dt)
        stepDrumVerbs(&direction, dt)
        flashDrums(&direction, base)
        flashLead(&direction)
        stepImpacts(&direction, features, live, at: position, base, dt)
        stepDetonation(&direction, features, at: position, base, dt)
        stepBassNotes(&direction, features, at: position, base, dt)
        stepMomentum(&direction, base, dt)
        stepSwellSound(&direction, live, base, dt)
        stepShapeMemory(&direction, base, dt)
        stepSteadySnare(&direction, at: position, base)
        stepFigure(&direction, base, dt)
        stepEchoes(&direction)
        stepTracerShowing(&direction, base, dt)
        stepLoudLead(&direction, features, at: position, base, dt)
        stepLocalTime(&direction, features, at: position, base, dt)
        stepBrutalKick(&direction, base, dt)
        stepSmallFlocks(&direction, features, at: position, base, dt)
        stepTempers(&direction, at: position, base, dt)
        stepVoiceManner(&direction, features, base, dt)
        hearFormSpread(direction, at: position, base, dt)
        stepShoaling(&direction, base, dt)
        stepListening(&direction, at: position, base, dt)
        leanListening(&direction)
        stepCircling(&direction, features, base, dt)
        stepBackgroundPart(&direction, features, at: position, base, dt)
        stepFarView(&direction, at: position, base, dt)
        stepLoudLight(&direction, live, at: position, base, dt)
        speak(&direction, onset: features.onsets.x)
    }
}
