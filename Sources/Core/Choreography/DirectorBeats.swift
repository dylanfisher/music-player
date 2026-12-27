/// The director's moves on a beat (ADR 0246, ADR 0249, ADR 0275), apart so its step stays
/// short: a phrase's downbeat ends a takeover, changes the look or fires its event, and a
/// bar's downbeat gives its accent.
extension Director {
    /// With no map, under Praised Leanings, hard music's cuts hold a formation for this many
    /// phrases (ADR 0502's amendment).
    static let heldPhrases = 3

    /// Why a comet is thrown that loosens a clumped flock.
    static let unclump = "unclump"

    /// What a beat's moves read of the step.
    struct BeatMoment {
        /// Whether the clock began a beat, and whether a phrase's downbeat began: the clock's
        /// count's, or the deep map's where its bars are sure, which needn't fall on a beat
        /// of the clock.
        var began: Bool
        var phrase: Bool
        /// A phrase's seconds where the deep map's bars are sure, nil where they aren't.
        var phraseSpan: Float?
        var beat: Float
        /// How long a look's change eases, and how long a look holds within a section.
        var lookEase: Float
        var withinSection: Float
        /// How far the track cuts on phrases, 0 to 1.
        var hardCut: Float
        var planning: Bool
        var mappedPosition: Double?
        var intense: Bool
        var traits: TrackCharacter.Traits
        var orchestrated: ParameterOrchestrator.Values
    }

    /// Fires the phrase's event `kind`, for `why`, into `direction`.
    mutating func fire(
        _ kind: PhraseEvent, why: String, into direction: inout Direction,
        orchestrated: ParameterOrchestrator.Values
    ) {
        switch kind {
        case .comet:
            if dropMoves.turns.holdsLive(seed: trackSeed) {
                note("\(why): comet held for the turn")
                return
            }
            direction.comet = orchestrated.directorComet
            // An unclump's comet is to stir the flock, which no other impact does.
            impacts.asks = why == Self.unclump ? nil : why
        case .hueJump:
            hueJump.target +=
                orchestrated.directorShift * (0.25 + 0.2 * random.next()) * hueLead.free
        case .spinFlip: spin.target = -spin.target
        case .flowFlip: flow.target = -flow.target
        case .spread:
            spreadShift.target =
                spreadShift.target > 0
                ? 0 : orchestrated.directorShift * (0.55 + 0.3 * random.next())
        }
        note("\(why): \(kind.rawValue)")
    }

    /// The moves on a beat the clock began or a phrase's downbeat: a takeover's end, a change
    /// of look and the phrase's event on a phrase's downbeat, the accent on a bar's.
    mutating func onBeat(
        _ direction: inout Direction, event: inout Event?, base: TuningValues,
        moment: BeatMoment
    ) {
        let (beat, lookEase, planning) = (moment.beat, moment.lookEase, moment.planning)
        let traits = moment.traits
        let count = clock.beats
        let phrase = moment.phrase
        if phrase {
            (phraseSeconds, phraseAt) = (trackSeconds - phraseAt, trackSeconds)
            evolveStyle(base: base)
        }
        // A change that marks no boundary may mingle its two looks (ADR 0281).
        let mingle = mingleThisBeat(moment: moment, base: base)
        // Read once: each read of a computed property of the director copies it onto this
        // frame, and no change of look touches the macro-events or the field takeover.
        let hidden = takenOver
        let bounded = zoomEnds(at: count)
        if looks.look.formation == .takeover,
            bounded || phrase && !hidden && count - lookBeat >= Self.takeoverBeats
        {
            // A takeover ends on a downbeat, gathering to a shape that fills the frame;
            // a calm track's takeover gathers over its slow ease, with no snap. A drop's
            // zoom gathers on its beat, so it is gone a bar after the drop, onto a dense look.
            // Else it waits out a field takeover or macro-event, which would hide the new look.
            let calm = !bounded && traits.calm > LookDirector.calmLooks
            dropMoves.zoomFrom = nil
            changeLook(
                .gather, over: calm ? lookEase : Self.gatherBeats * beat, base: base,
                among: bounded ? DropMoves.dense : nil)
            event = event ?? .look(looks.look.formation)
        } else if dropMoves.acts.holdsLook(at: count) {
            // A drop that acted on the look keeps it for its bars.
        } else if holdsLookNow || looks.mingle != nil {
            // A look that hasn't shown long enough to count is kept, and a mingle runs to its
            // end; and below, none starts under a macro-event or a field takeover, which
            // would break its showing at once.
        } else if dropMoves.acts.changesLook(at: count, since: lookBeat), !hidden,
            changeLook(.section, over: mingle ?? lookEase, base: base, mingle: mingle != nil)
        {
            event = event ?? .look(looks.look.formation)
        } else if cuts.stay.holdsLook, LookFrame.fixedLook(base).formation == .director {
            // After a run of cuts the look stays while the camera does (ADR 0428). A formation
            // the panel fixes stays anyway, and the hold would only skip the changes of the
            // look's other axes, turning every later draw.
        } else if cuts.stay.wantsEdge, moment.began, count % Self.barBeats == 0,
            changeForStay(over: lookEase, base: base)
        {
            event = event ?? .look(looks.look.formation)
        } else if LookFrame.fixedLook(base).formation == .director,
            phrase
                ? looks.band.isDue(
                    within: max(phraseSeconds, Float(phraseBeats) * beat), calm: traits.calm)
                : moment.began
                    && (looks.band.atCap(
                        within: moment.phraseSpan.map { -$0 }
                            ?? 2 * max(beat, phraseSeconds / Float(phraseBeats)))
                        || count % Self.barBeats == 0 && looks.band.visits.isOver),
            changeLook(
                .share, over: mingle ?? lookEase, base: base, hidden: hidden,
                mingle: mingle != nil)
        {
            // A stretch at its cap before the next phrase, or the free flock's time out of
            // its aim, on a phrase's downbeat; a phrase longer than the last can bring the
            // cap first, so on any beat a stretch two beats from it (ADR 0275). On sure bars
            // the phrases are known and the stretch waits for one, up to a phrase past its
            // cap where one held the look on its downbeat.
            // On sharp music a soft look's visit ends on the bar's downbeat nearest its cap
            // (ADR 0426).
            event = event ?? .look(looks.look.formation)
        } else if breakStep != nil {
            // While a dense break builds, its own changes of one axis stand for the phrase's:
            // a new look would hold the camera still through the break.
            if changeForBreak(began: moment.began, beat: beat, base: base) {
                event = event ?? .look(looks.look.formation)
            }
        } else if planning {
            // A long section changes look within it on a phrase's downbeat, at the pace's
            // rate, held longer by a slow body (plan item 29): hard music one axis, the rest its
            // formation.
            if phrase,
                sinceLook >= moment.withinSection
                    * BodyPace(base, shown, bodyWhen.share).lengthens * arcAnswer.dwell,
                changeWithin(moment, over: mingle, base: base, hidden: hidden)
            {
                event = event ?? .look(looks.look.formation)
            }
        } else if count % Self.sectionBeats == 0 && count - lookBeat >= Self.lookHoldBeats {
            if changeOrTurn(over: lookEase, base: base, hidden: hidden) {
                event = event ?? .look(looks.look.formation)
            }
        } else if moment.hardCut > 0.5, phrase, count - lookBeat >= phraseBeats {
            // Hard music cuts on phrases: a new formation every other one, or every third under
            // Praised Leanings (ADR 0502), one other axis on the rest and where none is offered.
            let every = base.isOn(.praisedLeanings) ? Self.heldPhrases : 2
            let reason: LookDirector.Reason =
                (count / phraseBeats) % every == 0
                    && offersForm(at: nil, after: 0, base) != false ? .section : .cut
            if changeLook(
                reason, over: mingle ?? beat, base: base, hidden: hidden,
                mingle: mingle != nil)
            {
                event = event ?? .look(looks.look.formation)
            }
        }
        beatAccents(&direction, event: &event, base: base, moment: moment)
    }

    /// A long section's change within it: hard music one axis, the rest its formation where one is
    /// offered (`ScenePressures`). Out of `onBeat`'s frame.
    @inline(never) private mutating func changeWithin(
        _ moment: BeatMoment, over mingle: Float?, base: TuningValues, hidden: Bool
    ) -> Bool {
        if moment.hardCut > 0.5 {
            return changeLook(
                .cut, over: mingle ?? moment.lookEase, base: base, hidden: hidden,
                mingle: mingle != nil)
        }
        return changeOrTurn(
            over: mingle ?? moment.lookEase, base: base, hidden: hidden, mingle: mingle != nil,
            at: moment.mappedPosition, after: moment.withinSection)
    }

    /// The phrase's event on its downbeat and the bar's accent, out of `onBeat`'s frame, which
    /// a debug build fills (ADR 0288): each read of a computed property of the director takes
    /// a slot the size of the director, and this is where `onBeat`'s were.
    @inline(never) mutating func beatAccents(
        _ direction: inout Direction, event: inout Event?, base: TuningValues,
        moment: BeatMoment
    ) {
        let (beat, planning, traits) = (moment.beat, moment.planning, moment.traits)
        let count = clock.beats
        let phrase = moment.phrase
        if phrase {
            idlePhrases += 1
            // Idle, every other phrase does nothing; nor does one while a macro-event holds
            // the flock, whose release is its event.
            if (!isIdle || idlePhrases % 2 == 1) && !macro.isActive && !spoken.leads {
                if !isIdle && (sinceBurst < Self.mergeBeats * beat || dropMoves.turns.isAnswered) {
                    // The drop's burst, on this downbeat or just before it, is its event.
                    event = event ?? .cue(.drop)
                } else {
                    // With the map, a comet lands on the first phrase of an intense
                    // section, and only there: a hard track's every phrase had been
                    // a chance of one, a dozen in a track. A look that hasn't shown
                    // long enough to count gets a gentle event instead.
                    let opens =
                        planning
                        && moment.mappedPosition.map { plan!.opensSection(at: $0) } == true
                    let intense = moment.intense
                    let choices =
                        isIdle
                        ? Self.idleEvents
                        : intense && !planning && !holdsLook
                            ? Self.phraseEvents : Self.gentleEvents
                    let kind = Self.held(
                        planning && intense && opens && lastPhrase != .comet && !holdsLook
                            ? .comet : random.pick(from: choices, avoiding: lastPhrase),
                        spin: Self.phraseSpin(looks))
                    fire(kind, why: "phrase", into: &direction, orchestrated: moment.orchestrated)
                    lastPhrase = kind
                    if event == nil || event == .look(looks.look.formation) {
                        event = .phrase(kind)
                    }
                }
            }
        } else if moment.began && count % Self.barBeats == 0 && !isIdle
            && drive >= Self.quietIntensity
            && (!macro.isActive || macro.isCompressing)
        {
            // A drop's compression holds the flock through the drop's hardest bars: their
            // accents still land, though its phrase events and new looks wait.
            direction.shock = base.float(.barAccent) * (1 - traits.calm)
            accent = 1
            event = event ?? .bar
        }
    }
}
