/// How close together the changes come while a dense break builds (plan entry 4d, ADR 0501's
/// amendment). The owner, round 9, at Squarepusher 2:58: "this is a series of big breakdowns,
/// mashups, quick build ups", and the director should know "when a drum fill and breakdown is
/// building up or going down" and move fast and jarring with it. The share rises with the
/// density while the fill's slope builds (`BreakIntensity`), and falls over a few bars once it
/// stops. Each step of it brings the camera's moves closer together on the bar, up to the jump
/// on every beat the hard patterns already have, and the look's changes of one axis, up to one
/// a bar. The beats they land on are the clock's: a hit only moves the share, so none is
/// answered. A calm build has no dense drums, so its share stays 0. Values in, values out.
struct BreakPace {
    /// The slopes a break starts and wholly counts as building at, over the ripple a steady
    /// one leaves.
    static let slopes: ClosedRange<Float> = 0.15...0.4
    /// How far under and over the track's threshold the density comes in and is whole.
    static let under: Float = 0.35
    static let over: Float = 0.1
    /// The beats the share rises and falls over.
    static let riseBeats: Float = 1
    static let fallBeats: Float = 8
    /// The share each step starts at.
    static let steps: [Float] = [0.15, 0.35, 0.6, 0.85]
    /// The beats between the look's changes at each step, a phrase of 16 down to a bar.
    static let lookBeats = [16, 8, 4, 4]

    private(set) var share: Float = 0

    /// The step for the share under Break Intensity `lever`, an index into `steps` and the bars
    /// of the camera's row (`CameraPattern`); nil under the first.
    func step(lever: Float) -> Int? { Self.steps.lastIndex { share * lever >= $0 } }

    /// Steps `dt` on the break's `slope` and `density`, for a track with `threshold`, at a beat
    /// `beat` long.
    mutating func advance(slope: Float, density: Float, threshold: Float, beat: Float, dt: Float) {
        let aim =
            TrackCharacter.smooth(slope, Self.slopes)
            * TrackCharacter.smooth(density, (threshold - Self.under)...(threshold + Self.over))
        share +=
            (aim - share)
            * SongCues.share(dt, (aim > share ? Self.riseBeats : Self.fallBeats) * beat)
    }
}

extension CameraCuts {
    /// Whether a building break's moves take the camera at `moment`: where it runs no sequence,
    /// or one whose busiest bar has no more moves than the break's step.
    func followsBreak(_ moment: Moment) -> Bool {
        guard let step = moment.breakStep, moment.opening == nil else { return false }
        guard let active = activeSequence, active.pattern != .breaks else { return true }
        return CameraPattern.moves(CameraPattern.row(.breaks).bars[step])
            >= CameraPattern.row(active.pattern).bars.map(CameraPattern.moves).max()!
    }

    /// A building break's moves, on the clock's beat `firing` where one is `due`: the step's bar
    /// of the row, counted from the clock's bar line. The first ends the sequence running.
    mutating func stepBreak(_ moment: Moment, due: Bool, firing: Int) {
        let stride = CameraPattern.Count.stride(moment.beatSeconds)
        guard due, firing % stride == 0, let step = moment.breakStep else { return }
        let move = CameraPattern.row(.breaks).bars[step][firing / stride % Director.barBeats]
        guard move != .rest else { return }
        if activeSequence?.pattern != .breaks {
            if activeSequence != nil {
                finishSequence(returning: false)
                stay.end()
            }
            activeSequence = Sequence(
                pattern: .breaks, totalBeats: .max, sign: 1, nudgeAngle: 0, nudgeElevation: 0,
                count: CameraPattern.Count(beatSeconds: moment.beatSeconds))
            started = .breaks
        }
        if move == .ease {
            startRotation(
                moment.formation.shotViews, moment: moment,
                beats: Float(Director.barBeats * stride))
        } else {
            jump(moment)
        }
    }
}

extension Director {
    /// The step of a building break's pace (`BreakPace`) while the camera is on its hard tier;
    /// nil with none.
    var breakStep: Int? { cuts.tier == .hard ? breaks.paceStep : nil }
    /// The step the camera's own moves take: less of one the less wild the part is.
    var cameraBreakStep: Int? {
        cuts.tier == .hard ? breaks.paceStep(share: cuts.course.wild) : nil
    }

    /// Whether the map's `position`, nil with none, is in the `lead` beats before the densest
    /// break's top, or in the bar after it, where the flock lets go.
    func nearBreakTop(at position: Double?, lead: Float) -> Bool {
        guard let position, let peak = plan?.breakPeak else { return false }
        let beats = Float(peak - position) / clock.beatSeconds
        return beats <= lead && beats > -Float(Self.barBeats)
    }

    /// The look's change of one axis while a dense break builds, on the bar lines its step
    /// leaves, eased over a quarter of the gap and never under a beat. The formation's showing
    /// goes on: its age, its count and what is drawn for each showing stay, so the camera isn't
    /// held for a new look. None while a change still eases or in a takeover. Out of `onBeat`'s
    /// frame, whose stack a debug build fills (ADR 0288).
    @inline(never) mutating func changeForBreak(
        began: Bool, beat: Float, base: TuningValues
    ) -> Bool {
        let stride = CameraPattern.Count.stride(beat)
        guard let step = breakStep, began, looks.progress >= 1, !takenOver,
            clock.beats % (BreakPace.lookBeats[step] * stride) == 0
        else { return false }
        let (shown, since, at) = (looks, sinceLook, lookBeat)
        let seconds = Float(BreakPace.lookBeats[step] * stride / Self.barBeats) * beat
        guard changeLook(.cut, over: seconds, base: base, quick: true) else { return false }
        looks.keepShowing(of: shown)
        (sinceLook, lookBeat) = (since, at)
        return true
    }
}
