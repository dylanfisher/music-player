/// What a corpus run reads of the director after each step (ADR 0273): the look and how far it
/// has eased in, the intensity, the character, the tempo, and the drivers the scorecard sets
/// beside the values they move. Plain values, so the tools that score a run need nothing
/// internal.
package struct DirectorTrace: Equatable {
    package var formation: Formation
    package var palette: Palette
    /// 0 as a look starts, 1 once it has eased in.
    package var lookProgress: Float
    package var intensity: Float
    package var fast: Float
    package var traits: TrackCharacter.Traits
    package var isBreakdown: Bool
    package var bpm: Float
    package var isLocked: Bool
    /// The mids, eased, and the shapes' spin rate they set, in radians a second (ADR 0260).
    package var mids: Float
    package var spinRate: Float
    /// The share of the hue the key pulls toward its own (ADR 0258).
    package var keyPull: Float
    /// The share of the beat since the beat clock's last, 0 up to 1.
    package var beatPhase: Float = 0
    /// The look whole, why it last changed and how many changes there have been, which tell a
    /// change of look from a palette's ease alone.
    package var look = Look.start
    package var lookReason = LookDirector.Reason.track
    package var lookChanges = 0
    /// The beat clock's beats, how far the flock is gathered for a drop (`Director.preparation`),
    /// and whether the camera runs a cut sequence or an eased view change.
    package var beats = 0
    package var preparation: Float = 0
    package var cameraSequence = false
    package var cameraTween = false
    /// The last planned drop's move and how many drops have had one (`DropMoves`).
    package var dropMove: DropMove?
    package var dropMoves = 0
    /// Who leads each channel and every driver's share, and the track's cast (99u2).
    package var leads = LeadVoice()
    package var cast: TrackCast?
    /// The colors on screen, nil with no scheme.
    package var scheme: ColorScheme?
    /// The shape's, the orbs' and the place's follows of their leads.
    var channels = LeadChannels()
}

extension Director {
    /// The trace after the step that gave `direction`.
    package func trace(_ direction: Direction) -> DirectorTrace {
        DirectorTrace(
            formation: looks.look.formation, palette: looks.look.palette,
            lookProgress: looks.progress, intensity: intensity.value, fast: intensity.fast,
            traits: character.traits, isBreakdown: cues.isBreakdown, bpm: clock.bpm,
            isLocked: clock.isLocked, mids: mids.value, spinRate: shapes.spinRate,
            keyPull: direction.color.keyPull, beatPhase: clock.phase, look: looks.look,
            lookReason: looks.lastReason, lookChanges: looks.changes, beats: clock.beats,
            preparation: preparation,
            cameraSequence: cuts.activeSequence != nil || cuts.loop.isOn,
            cameraTween: cuts.isTweening, dropMove: dropMoves.last, dropMoves: dropMoves.count,
            leads: leadVoice, cast: cast, scheme: direction.scheme, channels: leadChannels)
    }
}

extension DirectorTrace {
    /// Whether an onset's pulse that was `before` and is `now` starts a hit, as the flock
    /// hears one.
    package static func isOnset(_ now: Float, after before: Float) -> Bool {
        FlockEvents.isOnset(now, after: before)
    }
}
