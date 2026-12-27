import simd

/// The camera's rare moves (plan entry 4x, ADR 0583): a slow roll, a turn over the top, and a pass
/// through the form. On a phrase's first beat where the camera is free, one of them may be drawn, or,
/// nearly always, none: each track draws how it leans to each, which is often not at all, and a
/// section's start in a loud part and the bars after a burst make one likelier. Nothing says where in
/// a song one comes. Each is one eased motion of `seconds`, during which nothing else starts.
///
/// A move turns the view about one of the camera's own axes, by half a turn but for the roll. A view
/// from the far side has the same outline as the one it left, mirrored, so a shape that read still
/// reads where the move ends, and nothing has to bring the camera back. A form with an up of its own
/// does (`standsUp`): the view comes level as one shows. It is laid over the finished way
/// (`CameraRig`), so it crosses no pole and the formation's framing never pulls against it.
struct CameraRare {
    enum Kind: Int, CaseIterable, Sendable {
        case roll, over, pass
    }

    /// What the rig takes each frame.
    struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// The view's turn about its own axes, right, up and toward the eye, and what it was before
        /// a pass began; whether there is any.
        var turn = CameraRare.level
        var before = CameraRare.level
        var isTurned = false
        /// A pass: where the eye is along the line it came in on, 1 at its distance and -1 as far
        /// out on the other side, and how far it goes by to one side of the middle, in the flock's
        /// reaches; nil outside one.
        var along: Float?
        var aside = SIMD3<Float>.zero

        init() {}

        /// How far a pass is in, 0 at its ends to 1 as it goes by the middle.
        var into: Float { along.map { sin(.pi * 0.5 * (1 - $0)) } ?? 0 }

        var description: String {
            isTurned ? "turned \(turn.vector), along \(along ?? 1) aside \(aside)" : "level"
        }
    }

    /// What the draw reads.
    struct Moment {
        /// The part's energy, 0 to 1, how calm the music is, and how large the moment is.
        var energy: Float
        var calm: Float
        var large: Float
        /// Whether the look may be passed through.
        var passes: Bool
        /// The seconds there are for a move, and a bar's.
        var room: Float
        var bar: Float
    }

    static let level = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    static let salt: UInt32 = 0x0583_7A3E
    /// The log's words for a move, before its kind.
    static let note = "camera rare move: "
    /// A track leans to each kind by `leaning` of a draw less what is under the line: to about one
    /// kind in three not at all.
    static let line: Float = 0.35
    /// The chance of a move on a phrase's first beat, for a track that leans to one kind wholly:
    /// anywhere, and what the largest moment adds.
    static let chance: Float = 0.12
    static let largeChance: Float = 0.5
    /// How long after one another is unlikely.
    static let againSeconds: Float = 90
    /// A roll's turn, and the least and the most seconds a move takes, the most in loud music and in
    /// calm.
    static let rolls: ClosedRange<Float> = 0.5...Float.pi
    static let most: ClosedRange<Float> = CameraPace.most...14
    static let least: Float = 7
    /// How far a pass goes by the middle, in the flock's reaches, and how far its line and the turn
    /// over the top tilt, in radians.
    static let asides: ClosedRange<Float> = 0.45...0.75
    static let tilt: Float = 0.35
    /// A pass comes in from no nearer than this, in the flock's reaches: from closer the eye would
    /// be in the body for most of the way.
    static let passReaches: Float = 1.6
    /// The bars the camera stands at a move's end before anything else may start.
    static let standBars: Float = 1

    private var random: SeededRandom
    /// How far the track leans to each kind.
    private(set) var leans: [Float] = []
    /// Off, a turned view comes level (Camera Explore at 0).
    var isOn = true
    private(set) var frame = Frame()
    /// How the last frame was seen (`Director.saw`): the eye's distance in the flock's reaches, 0
    /// before there is one, and the wide canvas's share, whose view hardly turns, so that no move
    /// starts on it.
    var seen = (reaches: Float(0), wide: Float(0))
    /// The kind under way, or standing at its end; and how many there have been.
    private(set) var kind: Kind?
    private(set) var count = 0
    private var axis = SIMD3<Float>(0, 0, 1)
    private var angle: Float = 0
    private var elapsed: Float = 0
    private(set) var seconds: Float = 0
    private var stand: Float = 0
    private var from = level
    private var since: Float = .infinity

    init(seed: UInt32) {
        random = SeededRandom(seed: seed)
        reseed(seed)
    }

    /// A new track, which leans its own way. The view stays as it is turned, and a move under way
    /// goes on, so nothing jumps.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ Self.salt)
        leans = Kind.allCases.map { _ in max(random.next() - Self.line, 0) / (1 - Self.line) }
        (since, count) = (.infinity, 0)
    }

    /// Whether a move runs, or stands at its end, and nothing else may start.
    var holds: Bool { seconds > 0 }

    /// Forms with an up of their own, which a turned view would lose.
    static func standsUp(_ formation: Formation) -> Bool {
        [.fountain, .waveTerrain, .landscape].contains(formation)
    }

    /// Forms no move starts on: those, and the ones seen along one line, which read as well from its
    /// other end but not from beside it.
    static func holdsStill(_ formation: Formation) -> Bool {
        standsUp(formation) || [.mirror, .tunnel].contains(formation)
    }

    /// Each kind's weight at `moment`.
    func weights(_ moment: Moment) -> [Float] {
        Kind.allCases.map { kind in
            let lean = leans[kind.rawValue]
            switch kind {
            case .roll: return lean
            case .over: return lean * (0.6 + 0.4 * moment.large)
            // A dive into the body belongs to the loud and the large.
            case .pass:
                return moment.passes
                    ? lean * (1 - moment.calm) * (0.3 + 0.7 * max(moment.large, moment.energy)) : 0
            }
        }
    }

    /// Draws whether a move starts now, at `share` of the chance, and starts it. `recalled` is one an
    /// earlier showing of the section had, which comes back half the time.
    mutating func draw(_ moment: Moment, share: Float, recalled: Kind? = nil) -> Kind? {
        guard !holds else { return nil }
        let (any, pick) = (random.next(), random.next())
        let weights = weights(moment)
        let whole = weights.reduce(0, +)
        let fresh = 1 - exp(-since / Self.againSeconds)
        let chance = whole * (Self.chance + Self.largeChance * moment.large) * fresh
        var next: Kind?
        if let recalled, recalled != .pass || moment.passes {
            next = any < 0.5 * share ? recalled : nil
        } else if any < chance * share {
            var left = pick * whole
            next = Kind.allCases.first {
                left -= weights[$0.rawValue]
                return left < 0
            }
        }
        guard let next, start(next, moment) else { return nil }
        return next
    }

    /// Starts `kind`, where there is room for one.
    mutating func start(_ kind: Kind, _ moment: Moment) -> Bool {
        let side: Float = random.next() < 0.5 ? -1 : 1
        let (size, lean) = (random.next(), Self.tilt * (2 * random.next() - 1))
        var turn = Float.pi
        switch kind {
        case .roll:
            (axis, turn) = (SIMD3(0, 0, 1), BoundOutline.within(Self.rolls, size))
        case .over: axis = SIMD3(cos(lean), sin(lean), 0)
        case .pass: axis = SIMD3(sin(lean), cos(lean), 0)
        }
        axis *= side
        let speed = BoundOutline.within(CameraCourse.speeds, moment.energy)
        let most = BoundOutline.within(Self.most, moment.calm)
        let wanted = min(max(turn / speed, Self.least), kind == .pass ? CameraPace.most : most)
        guard moment.room >= wanted + Self.standBars * moment.bar else { return false }
        go(kind, by: turn, over: wanted, stand: Self.standBars * moment.bar)
        // The eye goes by on the side the view turns away from, so the middle stays in it.
        frame.aside =
            simd_cross(axis, SIMD3(0, 0, 1)) * BoundOutline.within(Self.asides, size)
        frame.along = kind == .pass ? 1 : nil
        since = 0
        count += 1
        return true
    }

    private mutating func go(_ kind: Kind?, by turn: Float, over seconds: Float, stand: Float) {
        (self.kind, angle, elapsed) = (kind, turn, 0)
        (self.seconds, self.stand, from) = (seconds, stand, frame.turn)
        frame.before = from
        frame.isTurned = true
    }

    /// Steps the move, whole at once on a `cut`, and brings the view level for a form that
    /// `standsUp`.
    mutating func step(dt: Float, cut: Bool, standsUp: Bool) {
        since += dt
        if standsUp, frame.isTurned, !holds {
            let back = frame.turn.inverse
            let near = back.real < 0 ? simd_quatf(vector: -back.vector) : back
            if near.angle > 1e-3 {
                axis = near.axis
                let speed = CameraCourse.speeds.upperBound
                go(nil, by: near.angle, over: max(near.angle / speed, Self.least), stand: 0)
            } else {
                frame = Frame()
            }
        }
        guard holds else { return }
        elapsed = cut ? max(elapsed, seconds) : elapsed + dt
        let share = ShotMove.moved(1, along: .minimumJerk, at: elapsed / seconds, speed: 0)
        frame.turn = simd_normalize(from * simd_quatf(angle: angle * share, axis: axis))
        if frame.along != nil { frame.along = 1 - 2 * share }
        if elapsed >= seconds { frame.along = nil }
        if cut || elapsed >= seconds + stand { (seconds, kind) = (0, nil) }
    }
}

extension CameraRare.Frame {
    /// The camera turned from `orientation` with its eye `distance` off, and how far its target moves
    /// for the pass, by a flock that reaches `reach`; less across a `wide` canvas, whose view hardly
    /// turns.
    func applied(
        to orientation: simd_quatf, distance: Float, reach: Float, wide: Float
    ) -> (way: simd_quatf, target: SIMD3<Float>) {
        guard isTurned else { return (orientation, .zero) }
        let turned = wide > 0 ? simd_slerp(turn, CameraRare.level, min(wide, 1)) : turn
        let way = simd_normalize(orientation * turned)
        guard let along else { return (way, .zero) }
        let eye = aside * reach * into + SIMD3(0, 0, distance * along)
        let straight = (orientation * before).act(eye) - way.act(SIMD3(0, 0, distance))
        return (way, straight * (1 - min(wide, 1)))
    }
}

extension Director {
    /// Tells the director the pose the last frame was drawn from, of a flock that reaches `reach`,
    /// how much of a wide canvas it was drawn for, and its mean `light`, nil for none counted.
    package mutating func saw(
        _ pose: CameraRig.Pose, reach: Float?, wide: Float, light: Float?
    ) {
        // Without the step back for the flocks beside the body, which comes from a late count: the
        // draws and the hits go by the distance.
        var pose = pose
        pose.floored /= pose.back
        cuts.explore.light = light
        loudLight.seen = light
        cuts.rare.seen = (pose.floored / (reach ?? FlockSpace.sphereRadius), wide)
        farView.saw(pose, reach: reach, wide: wide)
    }
}

extension CameraCuts.Frame {
    /// Whether the camera is on its way through the form, whose fog for a second or two says nothing
    /// of the view it is going to (`CameraFloor.heed`).
    package var passesThrough: Bool { rare.along != nil }
}

extension CameraCuts {
    /// The beats after a burst over which it still makes a moment large.
    static let largeBeats: Float = 48

    /// Draws a rare move on a phrase's first beat where the camera is `free`, and steps the one under
    /// way, before anything else moves.
    mutating func stepRare(_ moment: Moment, free: Bool) {
        rareStarted = nil
        guard free, moment.downbeat, moment.travels, course.share > 0, activeSequence == nil,
            !loop.isOn, tween == nil, !arcs.isOn, !laid.goesHome, !moment.assembling,
            moment.opening == nil,
            !CameraRare.holdsStill(moment.formation)
        else { return }
        let entered = moment.sectionStart ? 0.3 + 0.7 * course.energy : 0
        let burst = moment.beatsSinceBurst < Self.largeBeats ? 0.7 * course.energy : 0
        let whole = moment.formation.shapeKind.organicWhole
        rareStarted = rare.draw(
            CameraRare.Moment(
                energy: course.energy, calm: TrackCharacter.smooth(moment.calm, Ambience.calmRange),
                large: max(entered, burst),
                passes: moment.passes && !whole, room: moment.toBuild ?? .infinity,
                bar: Self.barSeconds(moment)),
            share: min(course.share, 1), recalled: memory.takeRare())
        if let rareStarted { memory.noted(rareStarted) }
    }

    /// Steps the turn the rare moves have given the view.
    mutating func turnRare(_ moment: Moment, dt: Float) {
        rare.step(
            dt: dt, cut: frame.cut, standsUp: !rare.isOn || CameraRare.standsUp(moment.formation))
        frame.rare = rare.frame
    }
}
