/// An opening that leads to a drop is filmed in smooth moves (ADR 0428). The owner, on a
/// dubstep track's first seconds: "too many quick camera transitions for the beginning of a
/// song that is leading to a big drop. it would be better to use a series of smooth
/// short-medium camera transitions". From the track's start to its map's first planned drop,
/// or to the silent stop that drop hits out of, the hard tier draws a sequence at `cutShare`
/// of its rate, and the shortest; where it would have cut or held still, and in place of a
/// section's quick tween or the medium tier's jump, the camera makes eased moves of one or two
/// bars, on a bar line once it has held `holdBars`. The build before that drop counts back in
/// eased moves along the line of sight where its jumps are a bar apart, and holds its last
/// bars, where they come closer. Every move ends by the opening's end, so none turns in the
/// stop's silence. A track with no map, or one whose map has no drop, has no opening. Values
/// in, values out.
struct OpeningMoves {
    /// The share of the cut rate left in an opening.
    static let cutShare: Float = 0.25
    /// The bars a move lasts, short or medium, drawn.
    static let moveBars: [Float] = [1, 2]
    /// The bars the camera holds after a move before the next.
    static let holdBars: Float = 2

    /// The draws of the moves' lengths and shots, apart from the cuts' streams so the cuts a
    /// track draws after its opening don't depend on how many moves it made.
    var random: SeededRandom
    /// The seconds since the last eased move ended, or since the opening began.
    private(set) var held: Float = 0

    init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0428_C0DE)
    }

    /// The seconds left of the opening at `position`, seconds into the track: to the first
    /// drop `plan` fires, or to the start of the stop it hits out of. Nil past it, and with no
    /// position, no plan or no drop.
    static func left(at position: Double?, plan: SongPlan?) -> Float? {
        guard let position, let plan,
            let first = plan.events.filter({ $0.isDrop && $0.found == nil }).min(by: {
                $0.seconds < $1.seconds
            })
        else { return nil }
        let section = plan.map.sections[first.section]
        let stop =
            first.restTimed
            ? SongPlan.stop(
                at: SongPlan.beatOnOrAfter(section.startSeconds, in: plan.beat),
                in: plan.map.deep)
            : nil
        let end = min(stop?.seconds ?? first.seconds, first.seconds)
        return position < end ? Float(end - position) : nil
    }

    /// Counts `dt` seconds held, or none while a move runs.
    mutating func step(dt: Float, moving: Bool) {
        held = moving ? 0 : held + max(dt, 0)
    }

    /// Whether the camera has held long enough for the next move, with bars `barSeconds` long:
    /// `holdBars`, less an eighth of a bar, as a move that arrives on a beat can end a frame or
    /// two after the bar line it is timed to.
    func isDue(barSeconds: Float) -> Bool {
        held >= (Self.holdBars - 0.125) * barSeconds
    }

    /// The next move's length in bars, at most `most`.
    mutating func drawBars(most: Float) -> Float {
        let drawn = Self.moveBars[
            min(Int(random.next() * Float(Self.moveBars.count)), Self.moveBars.count - 1)]
        return min(drawn, most)
    }
}

extension CameraCuts {
    /// A bar's seconds at `moment`, in the pattern's beats.
    static func barSeconds(_ moment: Moment) -> Float {
        Float(Director.barBeats * CameraPattern.Count.stride(moment.beatSeconds))
            * moment.beatSeconds
    }

    /// The whole bars left of the opening at `moment` but a beat, as a move that arrives on a
    /// beat can end up to a beat past its length; 0 out of one.
    static func openingBars(_ moment: Moment) -> Float {
        let beat = barSeconds(moment) / Float(Director.barBeats)
        return max(((moment.opening ?? 0) - beat) / barSeconds(moment), 0).rounded(.down)
    }

    /// An opening's eased move (`OpeningMoves`): a rotation to a view of the shape showing, or
    /// with none a turn of the gentle tween's size, over one or two bars drawn from the
    /// opening's own stream, ending by the opening's end; none with less than a bar of it left.
    /// One that would run into the first drop's preparation ends before it, no shorter than the
    /// shortest an opening draws, a bar, or doesn't start (`CameraPace.fitted`).
    mutating func openingMove(_ moment: Moment) {
        let most = Self.openingBars(moment)
        guard most >= 1 else { return }
        let views = moment.formation.shotViews
        let stride = Float(CameraPattern.Count.stride(moment.beatSeconds))
        let bars = openingMoves.drawBars(most: most)
        swap(&random, &openingMoves.random)
        defer { swap(&random, &openingMoves.random) }
        startRotation(
            views, moment: moment, beats: bars * Float(Director.barBeats) * stride,
            shortest: Self.barSeconds(moment))
    }

    /// Whether an opening's move is due on this step: in the opening with a bar of it left, on
    /// a bar line, with no sequence running or waiting, no move running and the camera held
    /// `holdBars`.
    func opensMove(_ moment: Moment, waiting: Bool) -> Bool {
        Self.openingBars(moment) >= 1 && moment.barLine && activeSequence == nil && !waiting
            && tween == nil && openingMoves.isDue(barSeconds: Self.barSeconds(moment))
    }

    /// A build's jump in an opening, eased over a bar along the line of sight, in to `buildIn`
    /// of the distance the build started from or back out to it; only where the row's jumps
    /// are a bar apart, `beats` the pattern's beats to the drop, and the bar ends by the
    /// opening's end. Its last bars, where the jumps come closer, hold.
    mutating func easeBuild(in closer: Bool, beats: Int, row: CameraPattern, moment: Moment) {
        guard beats > (row.bars.count - 1) * Director.barBeats, Self.openingBars(moment) >= 1
        else { return }
        startTween(
            turn: 0, toElevation: frame.elevation,
            toDistance: buildDistance * (closer ? Self.buildIn : 1),
            seconds: Self.barSeconds(moment), least: Self.tweenSeconds.lowerBound)
    }
}
