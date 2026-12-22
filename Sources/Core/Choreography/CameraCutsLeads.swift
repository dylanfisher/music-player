import Analysis

/// The leads the camera's patterns lock to besides the kick (99v2c, ADR 0365): the backbeat on
/// the deep map's sure bar and the riff's changes, the most confident one, never summed with
/// another (rule 12).
extension CameraCuts {
    /// What the director hears of the leads this step.
    struct Leads: Equatable {
        /// How sure four on the floor is, 0 to 1.
        var kick: Float = 0
        /// The beat of the deep map's sure bar nearest now, in the pattern's beats, where a
        /// bar is four or two of them; nil elsewhere. And how sure its even beats are the
        /// backbeat (`SongPlan.Phrases.backbeat(at:beatSeconds:stride:)`).
        var barBeat: Int?
        var downbeat: Float = 0
        /// How sure the riff's figure is (the lead voice's measure); how often it changes, or
        /// its length where it doesn't, in the clock's beats; and whether it changed this step.
        var riff: Float = 0
        var riffBeats: Float = 0
        var riffChanged = false
        /// The clock's beats to the planned drop the build prepares for; nil with none. And
        /// whether the music rests (is silent), where the build holds.
        var toDrop: Float?
        var resting = false
    }

    /// The most confident lead the moment's sequence locks to, its row not left out: the
    /// backbeat from the sure downbeat's least confidence, the riff from the confidence at
    /// which a driver leads, either over the kick's; else the kick, whose rows are drawn.
    func lock(_ moment: Moment) -> CameraPattern.Lock {
        let leads = moment.leads
        var best = (lock: CameraPattern.Lock.kick, confidence: leads.kick)
        if leads.barBeat != nil, !offRows.contains(.backbeat),
            leads.downbeat >= SongPlan.Phrases.leastDownbeat, leads.downbeat > best.confidence
        {
            best = (.backbeat, leads.downbeat)
        }
        if !offRows.contains(.riff), leads.riff >= TrackerRun.leading,
            leads.riff > best.confidence
        {
            best = (.riff, leads.riff)
        }
        return best.lock
    }

    /// A sequence starting at `moment` takes the row of the lead it locks to in place of
    /// the one drawn or planned: the backbeat's counts from the sure bar's beat.
    func lock(_ sequence: inout Sequence, moment: Moment) {
        switch lock(moment) {
        case .backbeat:
            sequence.pattern = .backbeat
            sequence.count.barStart = (moment.leads.barBeat ?? 0) % Director.barBeats
        case .riff:
            sequence.pattern = .riff
        case .kick, .drop, .breaks:
            break
        }
    }

    /// The riff's row on a beat: after a change of its figure, an arrival to a view, or with
    /// none a turn of the gentle tween's size, over the beats to its next change less the beat
    /// it was heard late by, at least one of the pattern's beats and at most two bars.
    mutating func turnWithTheRiff(_ views: [ShapeView], moment: Moment, stride: Int) {
        guard riffChanged else { return }
        riffChanged = false
        riffTurned = true
        let pattern = Float(stride)
        let beats = min(
            max(moment.leads.riffBeats - pattern, pattern), 2 * Float(Director.barBeats) * pattern)
        startRotation(views, moment: moment, beats: beats)
    }
}
