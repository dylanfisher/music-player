import Analysis
import Foundation

/// The shape library's drive for `Director` (ADR 0260), apart so the director's step stays
/// short.
extension Director {
    /// The beats a look holds once it starts, so its showing lasts the 8 beats it needs to
    /// count as shown, and a beat for its ease (99u's Time on shape).
    static let shapeFloorBeats: Float = 9

    /// How long a change on this beat mingles (`mingleSeconds`), after a stretch at its cap, or a
    /// soft visit over (ADR 0426), ends a running mingle as a boundary does. Out of `onBeat`'s
    /// frame, which a debug build fills (ADR 0288).
    @inline(never) mutating func mingleThisBeat(moment: BeatMoment, base: TuningValues) -> Float? {
        let beat = moment.beat
        let mingle = mingleSeconds(
            hardCut: moment.hardCut, beat: beat, base: base,
            hardPhrase: (
                phraseIndex(at: moment.mappedPosition, sure: moment.phraseSpan != nil),
                moment.phraseSpan ?? Float(phraseBeats) * beat
            ))
        // The band still counts the look a mingle that starts on this step leaves, whose cap is
        // no reason to end it (ADR 0553).
        if looks.mingle != nil, looks.band.formation == looks.look.formation,
            looks.band.atCap(within: 0) || looks.band.visits.isOver
        {
            looks.unmingle(over: beat)
        }
        return mingle
    }

    /// Whether the look on screen is held, as `holdsLook`, except by a soft visit that is over
    /// (ADR 0426). The beats before the drums come in with a look of their own hold that one too,
    /// or the drums got none (ADR 0576). Out of `onBeat`'s frame (ADR 0288).
    @inline(never) var holdsLookNow: Bool {
        holdsLook && !looks.band.visits.isOver || entranceAnswer.kit.holdsLook
            || spoken.holdsLook(sinceLook)
    }

    /// Whether a look's showing, a shape's or an older formation's, is younger than
    /// `shapeFloorBeats`: live bursts, comets, macro-events, takeovers, camera cuts and changes
    /// of look wait for it or pick another moment. A planned drop, a hand's pick and a new
    /// track still come at once (rule 3). Nor does one start in the beats before the drums come
    /// in with a look of their own (`DrumEntrance`), which would then be too young to follow.
    @inline(never) var holdsLook: Bool {
        sinceLook < Self.shapeFloorBeats * clock.beatSeconds || entranceAnswer.kit.holdsLook
            || spoken.holdsLook(sinceLook)
    }

    /// The weight past which a macro-event or a field takeover hides the picture, and so
    /// breaks a look's showing.
    package static let hidingWeight: Float = 0.5

    /// Whether a macro-event or a field takeover holds the picture, in or fading out past
    /// `hidingWeight`: a look that started now would be broken as it starts.
    var takenOver: Bool {
        macro.isActive || field.isActive || macro.frame.weight > Self.hidingWeight
            || field.frame.weight > Self.hidingWeight
    }

    /// Steps `shapes` a frame on what the director heard and planned, writes the shapes'
    /// phase, twist, pump and spin and the audio-reactive shapes' music to `direction`, and
    /// `look` with the variants it drew, then the frame's mingle (ADR 0281), whose new shape
    /// is one of those, with a loud part's share of each look's forces taken toward none.
    mutating func driveShapes(
        _ direction: inout Direction, _ look: inout ShapeMix, features: LiveFeatures, dt: Float,
        beat: Float, began: Bool, kicked: Bool, phrase: Bool, section: Bool, lowOnset: Float,
        loud: Float, base: TuningValues
    ) {
        let tapped = features.isTapped
        let presence = colorist.layers.presence
        let onsets = min(intensity.onsetRate / ShapeMusic.streamOnsets, 1)
        let note = Self.cymaticsNote(
            led: leadChannels.shape.pull > 0 ? shapeNote(features) : nil,
            own: ownNote(features), fast: leadChannels.shape.fast)
        let body = BodyPace(base, shown, bodyWhen.share)
        var moment = ShapeDrive.Moment(
            dt: dt, bpm: clock.bpm, isLocked: clock.isLocked, beatSeconds: beat,
            phraseDownbeat: phrase, lowOnset: lowOnset,
            mids: mids.target, drive: drive, build: build.value, calm: shown.calm,
            hardness: shown.hardness, formation: looks.look.formation,
            // Rule 8: no retie or nova on a burst or comet, after a burst, in a
            // macro-event or while the flock gathers for a planned event.
            busy: holdsCadence(direction) || macro.isActive,
            cameraAlong: cameraAlong, bands: tapped ? features.bands : .zero,
            kicked: kicked, onsetRate: intensity.onsetRate, intensity: intensity.value,
            arrangement: 0.5 * onsets + 0.5 * (presence.sum() / 4),
            barBegan: began && clock.beats % Self.barBeats == 0,
            sectionStart: sectionStarts(entered: section, began: began),
            note: note.key, noteFast: note.fast,
            lean: leadChannels.lean, leanPull: leadChannels.shape.pull * (1 - leadPart.leading))
        (moment.bodyCalm, moment.bodyPace) = (body.calm, body.motion)
        direction.accentPace = base.isOn(.softLimits) ? body.given : .zero
        (moment.clarity, moment.axis) = (base.float(.formClarity), looks.geometry.axis)
        (moment.still, moment.hardViews) = (cuts.still, base.float(.hardViews))
        moment.free = looks.shape.free
        let driven = shapes.advance(moment, look: look)
        (direction.shapeParams, direction.shapeMusic, direction.shapeOrganic, look) =
            (driven.params, driven.music, driven.organic, driven.mix)
        if shapes.organic.narrowed > 0 {
            // The calm haze's push would leave the figure a quarter of its pull (ADR 0513).
            let firm = direction.ambience.formationPull(
                firm: ShapeOrganic.narrowFirm * shapes.organic.narrowed)
            direction.ambience.formationPull +=
                (firm - direction.ambience.formationPull) * shapes.organic.narrowed
        }
        direction.body = driven.body
        // Bound Outline is the outline's top; its 0 keeps the sphere (`BoundOutline`).
        direction.body.outline.amount *= base.float(.boundOutline)
        direction.body.free.share *= base.float(.boundOutline) * spoken.left
        // Hard music's band turns the flock back on a sphere: drawn out along the tunnel, the
        // outline's own band, which holds a fast flock too, takes its place (ADR 0513).
        direction.body.band *= 1 - direction.body.outline.walls * base.float(.boundOutline)
        // The ambience's give keeps the drift off a sparse calm frame; the lead's aim is the
        // music's and stays.
        direction.body.aim *= direction.ambience.aim
        // A line with a part of its own moves that, not the whole form (ADR 0557).
        let own = direction.body.aim
        let given = 1 - leadPart.leading
        direction.body.aim =
            given == 1
            ? leadChannels.place.mixed(own, leadChannels.aim)
            : own + (leadChannels.aim - own) * (leadChannels.place.pull * given)
        direction.body.held = leadChannels.place.pull * given
        direction.melodyPath = MelodyPath.target(leadChannels, seconds: trackSeconds)
        mingle(&direction, look, dt: dt, beat: beat, loud: loud, base: base)
    }

    /// The pitch class cymatics shows and whether it retunes a beat after a change: the
    /// shape's lead's note, `led`, while a voice takes the shape, at its pace (`fast`, else
    /// 2 s); else the director's own, `own`, with the old wait of a beat, so a Lead voice of 0
    /// is the old cymatics.
    static func cymaticsNote(led: Int?, own: Int?, fast: Bool) -> (key: Int?, fast: Bool) {
        led.map { ($0, fast) } ?? (own, true)
    }

    /// The pitch class cymatics shows with no voice taking the shape (rule 12): the newest
    /// struck note while the piano's glints are in, the synth motif's while it is clear, the
    /// melody's last; nil with none of them clear. The octave isn't used: the twelve modes are
    /// indexed by the class alone.
    func ownNote(_ features: LiveFeatures) -> Int? {
        guard features.isTapped else { return nil }
        if piano.weight > PianoKeys.sure, features.notes[1] > 0 {
            return PitchMap.pitchClass(of: features.notes[0])
        }
        let synth = features.synth
        if synth.motifConfidence > Melody.clear {
            return PitchMap.pitchClass(of: PitchMap.key(ofMotifFrequency: synth.motifFrequency))
        }
        return melody.confidence > Melody.clear ? melody.note : nil
    }
}
