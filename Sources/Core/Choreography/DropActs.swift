import Foundation
import simd

/// What a drop does to the look that is there, where it keeps it (ADR 0543): the flock is pulled
/// in, drawn out, pushed or turned (`Act`, whose forces are `DropActShaders`') while the camera
/// plunges, backs off, swings round, rises or stands (`View`). Which, which way and how far are
/// drawn for each drop, weighed by the look, the drop's size and leanings the track drew for
/// itself, so no song follows a set journey; no act and no view comes twice running. The look
/// changes bars later. Values in, values out.
package struct DropActs {
    /// What takes the flock.
    package enum Act: Int, CaseIterable, Sendable {
        /// Drawn in toward a place off its middle, unevenly, and let go.
        case pull
        /// Drawn out along a line and in across it, in bent tongues.
        case stretch
        /// A gust across it from one side, in uneven lobes.
        case push
        /// Turned about a line, the inner part faster than the outer.
        case turn
    }

    /// What the camera does with it.
    enum View: Int, CaseIterable {
        case none, plunge, pullBack, swing, rise
    }

    /// What the renderer takes each frame.
    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How hard the act takes hold now and in the step before, 0 to 1.
        package var amount: Float = 0
        package var before: Float = 0
        package var act = Act.pull
        /// Its line as seen, right, up and toward the eye, of length 1, which the renderer sets
        /// in the flock's space as the act starts.
        package var way = SIMD3<Float>(1, 0, 0)
        /// Its lobes' seed, a whole number a float holds, new with each act.
        package var seed: Float = 0
        /// Its lobes' noise, the act's own seed or a run of gusts' (`LoudLead`), and how far it is
        /// one of a quick run, which takes a part of the flock, 0 to 1 (`Gesture`).
        package var lobes: Float = 0
        package var quick: Float = 0

        package var description: String {
            amount > 0 || before > 0 ? "\(act) amount \(amount) seed \(seed)" : "no act"
        }
    }

    /// One of the camera's values on its way: a minimum-jerk move that carries the speed of the
    /// one it cuts in on.
    struct Glide {
        private(set) var value: Float
        private var from: Float
        private var delta: Float = 0
        private var speed: Float = 0
        private var elapsed: Float = 0
        private var seconds: Float = 0

        init(_ value: Float) { (self.value, from) = (value, value) }

        /// Goes to `target` over `seconds`, starting `struck` times its mean speed faster than it
        /// moves now.
        mutating func go(to target: Float, over seconds: Float, struck: Float = 0) {
            let velocity =
                self.seconds > 0
                ? ShotMove.minimumJerkSlope(
                    delta, at: elapsed / self.seconds, speed: speed * self.seconds) / self.seconds
                : 0
            let seconds = max(seconds, 0.05)
            (from, delta) = (value, target - value)
            speed = velocity + struck * delta / seconds
            (elapsed, self.seconds) = (0, seconds)
        }

        mutating func step(dt: Float) {
            guard seconds > 0 else { return }
            elapsed = min(elapsed + dt, seconds)
            value =
                from
                + ShotMove.moved(
                    delta, along: .minimumJerk, at: elapsed / seconds, speed: speed * seconds)
            if elapsed >= seconds { self = Glide(value) }
        }
    }

    /// What the weights read as a drop fires.
    struct Moment {
        /// The drop's size, 1 for the largest.
        var size: Float
        /// How far the look spreads the flock, 0 to 1, and how calm the part is.
        var spread: Float
        var calm: Float
        /// Whether the figure keeps one distance (ADR 0302), how near the look already stands, 0 to
        /// 1, and whether the camera's own moves are off (Camera Cuts at 0).
        var keepsDistance = false
        var near: Float = 0
        var stands = false
        /// How much less likely a move of the camera is (`SlowChange.steadies`), 0 to 1.
        var steady: Float = 0
        /// How gentle the track is (`SlowChange.gentle`), where the act comes slowly.
        var gentle: Float = 0
        /// The fastest the camera may turn over a bar, in radians a second, and a beat's
        /// seconds.
        var turnCeiling: Float = 2.5
        var beat: Float = 0.5
    }

    /// The share of drops that keep the look: of those whose move would take the frame, and of
    /// the rest. At Drops Act on Look 1.
    static let takeoverShare: Float = 0.5
    static let plainShare: Float = 0.8
    /// The swells in a row a look is kept through, drawn, where the music swells throughout: it has
    /// one every few bars, and one shape that lives through several shows more than a new one on
    /// each. Where it swells less, each uses up more of them, at most by this much (ADR 0560).
    static let keptSwells = 4...8
    static let leastSwelling: Float = 0.2
    /// The beats after a swell up to which the look is kept, so one is free again where no more
    /// come, after a lone one and where the music swells throughout, and those over which the one
    /// that changes it may.
    static let swellBeats: ClosedRange<Float> = 24...96
    static let changingBeats = 8
    /// The beats a drop keeps the look for, drawn, before it changes.
    static let keptBeats = [16, 24, 32]
    /// The seconds an act comes in over, and the beats it holds and lets go over at full size.
    static let inSeconds: Float = 0.06
    static let holdBeats: [Act: Float] = [.pull: 1.5, .stretch: 2, .push: 1.4, .turn: 3]
    static let outBeats: Float = 2
    /// On a gentle track: the seconds it comes in over, how much longer it holds and goes, and how
    /// much less hard it is, since it lasts; and from how gentle no drop starts a burst's shock,
    /// which throws the body apart in one frame. The owner, on Untitled60: "the pull apart should be
    /// slower and appropriate to the vibe of the music".
    static let gentleIn: Float = 1.8
    static let gentleLonger: Float = 1.5
    static let gentleSofter: Float = 0.5
    static let unshocked: Float = 0.5
    /// How near a plunge comes and how far a pull back goes, as shares of the distance, how far
    /// round a swing takes the camera and how high a rise, in radians: at the smallest drop and
    /// the largest.
    static let plunges = (small: Float(0.75), large: Float(0.52))
    static let pullsBack = (small: Float(1.25), large: Float(1.65))
    static let swings = (small: Float(0.45) * .pi, large: Float.pi)
    static let rises = (small: Float(0.35), large: Float(1.2))
    /// The beats a move of the distance or the height goes out over, stands for and comes back
    /// over; a swing takes as long as the turn's ceiling asks and stays round.
    static let goBeats: Float = 2
    /// How fast the drop starts them, in their mean speed: from rest, the first third of a second
    /// showed nothing.
    static let struck: Float = 1.2
    static let standBeats: Float = 6
    static let backBeats: Float = 16
    private static let salt: UInt32 = 0x0543_AC75

    private(set) var frame = Frame()
    private(set) var act: Act?
    private(set) var view: View?
    /// How many acts have started, for the tests and the trace.
    private(set) var count = 0
    private var nearness = Glide(1)
    private var turn = Glide(0)
    private var height = Glide(0)
    private var stand: Float?
    private var back: Float = 0
    private var since: Float = .infinity
    private var length = (hold: Float(0), out: Float(0))
    private var strength: Float = 0
    private var into = inSeconds
    /// The clock's beats up to which the look is kept, and on which it changes.
    private var kept: Int?
    private var changes: Int?
    /// The swells to come that the look is kept through, nil before a track's first.
    private var swells: Float?
    /// The clock's beats from and up to which a swell's look stays.
    private var stays = 0..<0

    /// Whether the look is kept on the beat `count`.
    func holdsLook(at count: Int) -> Bool { kept.map { count < $0 } == true }

    /// Whether the look changes on the beat `count`, a bar's first, the look shown since the
    /// beat `since`.
    func changesLook(at count: Int, since: Int) -> Bool {
        guard let changes, count % Director.barBeats == 0 else { return false }
        return count >= changes && since < changes
    }

    mutating func startTrack() {
        (act, view, count, swells, stays) = (nil, nil, 0, nil, 0..<0)
        sought()
    }

    /// A seek: the act belongs to its drop's place, and the camera goes back at once with it.
    mutating func sought() {
        since = .infinity
        (kept, changes, stand) = (nil, nil, nil)
        (nearness, turn, height) = (Glide(1), Glide(0), Glide(0))
    }

    /// A drop with a move of its own: the act lets go and the camera goes back.
    mutating func letGo(over seconds: Float) {
        (kept, changes, stand) = (nil, nil, nil)
        if since < length.hold { since = length.hold }
        goBack(over: seconds)
    }

    private mutating func goBack(over seconds: Float) {
        nearness.go(to: 1, over: seconds)
        height.go(to: 0, over: seconds)
    }

    /// The draws of `drop` on a track of `seed`, from a stream of its own.
    static func stream(_ drop: SongPlan.Event, seed: UInt32) -> SeededRandom {
        SeededRandom(
            seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: drop.key) &* 0x85EB_CA6B))
    }

    /// Whether `drop` keeps the look, by `draw`, 0 to 1, at the lever's `lever`.
    static func keeps(_ drop: SongPlan.Event, draw: Float, lever: Float) -> Bool {
        draw < (drop.takesOver ? takeoverShare : plainShare) * lever
    }

    /// Counts a swell on the clock's beat `count`, in music that swells by `swelling`, and returns
    /// whether the look is kept through it. The one that isn't changes it, and the next look's swells are drawn; one that `waits` for
    /// its cycle's turn leaves the change to a later one.
    mutating func keepsThroughSwell(
        at count: Int, swelling: Float = 1, waits: Bool = false, random: inout SeededRandom
    ) -> Bool {
        let span = Self.keptSwells
        let drawn = Float(span.lowerBound + Int(random.next() * Float(span.count)))
        let keeps = swells != 0 || waits
        let used = 1 / max(swelling, Self.leastSwelling)
        swells = keeps ? max((swells ?? drawn) - used, 0) : drawn
        let beats = Self.swellBeats
        let held = beats.lowerBound + (beats.upperBound - beats.lowerBound) * swelling
        stays = count + (keeps ? 0 : Self.changingBeats)..<count + Int(held)
        return keeps
    }

    /// Whether a swell's look stays on the beat `count`.
    func staysThroughSwells(at count: Int) -> Bool { stays.contains(count) }

    /// The track's own leaning toward the choice `index`, 0.35 to 1.65.
    static func leaning(_ index: Int, seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ salt ^ (UInt32(index + 1) &* 0x9E37_79B1))
        return 0.35 + 1.3 * random.next()
    }

    static func weight(_ act: Act, _ moment: Moment) -> Float {
        switch act {
        // A spread flock has far to come in; a packed one has room to go out.
        case .pull: 0.4 + 1.2 * moment.spread
        case .stretch: 1.4 - 0.8 * moment.spread
        case .push: 0.6 + 0.6 * moment.size
        case .turn: 1
        }
    }

    /// `act` is what the flock does with it.
    static func weight(_ view: View, with act: Act, _ moment: Moment) -> Float {
        if moment.stands { return view == .none ? 1 : 0 }
        let moves = 1 - moment.steady
        let distance: Float = moment.keepsDistance ? 0 : moves
        switch view {
        // Where the flock's own move is enough: a small drop's oftener.
        case .none: return 1.4 - moment.size
        // Into a pull, or from near, it would fill the frame with one lump or with haze; a pull
        // back shows a stretch whole.
        case .plunge: return distance * (act == .pull ? 0.3 : 1.2) * (1 - moment.near)
        case .pullBack: return distance * (act == .stretch || act == .push ? 1.3 : 0.7)
        // With a turn it would undo or double what the flock does.
        case .swing: return moves * (act == .turn ? 0.3 : 1.1) * (0.4 + 0.6 * moment.size)
        case .rise: return 0.9 * moves
        }
    }

    private static func pick<Choice>(
        _ choices: [(Choice, Float)], random: inout SeededRandom
    ) -> Choice {
        var left = random.next() * choices.reduce(0) { $0 + $1.1 }
        for (choice, weight) in choices {
            if left < weight { return choice }
            left -= weight
        }
        return choices.last!.0
    }

    /// Starts `drop`'s act at `moment` on the clock's beat `count`, drawing from `random`, and
    /// returns what it is, for the log. One that `keeps` the look holds it for its bars.
    mutating func start(
        _ drop: SongPlan.Event, _ moment: Moment, at count: Int, seed: UInt32, keeps: Bool = true,
        random: inout SeededRandom
    ) -> String {
        let size = min(max(moment.size, 0), 1)
        let next = Self.pick(
            Act.allCases.filter { $0 != act }.map {
                ($0, Self.weight($0, moment) * Self.leaning($0.rawValue, seed: seed))
            }, random: &random)
        let seen = Self.pick(
            View.allCases.filter { $0 == .none || $0 != view }.map {
                (
                    $0,
                    Self.weight($0, with: next, moment)
                        * Self.leaning(Act.allCases.count + $0.rawValue, seed: seed)
                )
            }, random: &random)
        (act, view) = (next, seen)
        self.count += 1
        // Mostly across the picture, where it shows, and at no set angle.
        let angle = 2 * Float.pi * random.next()
        let depth = 1.2 * random.next() - 0.6
        let across = (1 - depth * depth).squareRoot()
        frame.act = next
        frame.way = SIMD3(across * cos(angle), across * sin(angle), depth)
        frame.seed = Float(Int(random.next() * 4095) + 1)
        frame.lobes = frame.seed
        since = 0
        strength = (0.55 + 0.45 * size) * (1 - Self.gentleSofter * moment.gentle)
        into = Self.inSeconds + (Self.gentleIn - Self.inSeconds) * moment.gentle
        let longer = 1 + Self.gentleLonger * moment.gentle
        let own = 0.8 + 0.4 * random.next()
        length = (
            into + Self.holdBeats[next]! * own * (0.6 + 0.4 * size) * moment.beat * longer,
            Self.outBeats * moment.beat * longer
        )
        move(seen, moment, size: size, random: &random)
        (kept, changes) = (nil, nil)
        if keeps { keepLook(drop, at: count, random: &random) }
        return "\(next), camera \(seen)"
    }

    /// Keeps the look for `drop`'s bars from the clock's beat `count`; `staysThroughSwells` keeps
    /// a swell's.
    mutating func keepLook(
        _ drop: SongPlan.Event, at count: Int, random: inout SeededRandom
    ) {
        guard drop.found != .swell else { return }
        let until = Self.keptBeats[Int(random.next() * 2.999)]
        (kept, changes) = (count + until, count + until)
    }

    /// Turns the camera slowly by `angle` over `seconds`, on no hit.
    mutating func sway(_ angle: Float, over seconds: Float) {
        turn.go(to: turn.value + angle, over: seconds)
    }

    /// Sends the camera on `view`.
    private mutating func move(
        _ view: View, _ moment: Moment, size: Float, random: inout SeededRandom
    ) {
        let beat = moment.beat
        let far = (0.8 + 0.2 * random.next()) * size * (1 - 0.5 * moment.calm)
        let side: Float = random.next() < 0.5 ? -1 : 1
        func between(_ range: (small: Float, large: Float)) -> Float {
            range.small + (range.large - range.small) * far
        }
        let go = max(Self.goBeats * beat, 0.7) * (1 + moment.calm)
        // What the last drop left out goes back as this one's goes.
        goBack(over: 2 * go)
        stand = nil
        switch view {
        case .none: return
        case .plunge: nearness.go(to: between(Self.plunges), over: go, struck: Self.struck)
        case .pullBack: nearness.go(to: between(Self.pullsBack), over: go, struck: Self.struck)
        case .rise: height.go(to: side * between(Self.rises), over: 1.5 * go, struck: Self.struck)
        case .swing:
            let angle = between(Self.swings)
            turn.go(
                to: turn.value + side * angle,
                over: max(
                    1.5 * go,
                    ShotMove.leastSeconds(
                        turn: angle, fastest: 4, ceiling: moment.turnCeiling,
                        bar: Float(Director.barBeats) * beat)), struck: Self.struck)
            return
        }
        stand = 1.5 * go + Self.standBeats * beat
        back = Self.backBeats * beat
    }

    /// Steps the act on `direction`, whose camera's own values are the director's cuts'.
    mutating func step(_ direction: inout Direction, dt: Float) {
        frame.before = frame.amount
        since += dt
        let whole = length.hold + length.out
        frame.amount =
            since < whole
            ? strength * TrackCharacter.smooth(since, 0...into)
                * (1 - TrackCharacter.smooth(since, length.hold...whole)) : 0
        direction.dropAct = frame.amount > 0 || frame.before > 0 ? frame : Frame()
        // A cut composes its own view, and hides that this one goes.
        if direction.camera.cut {
            (nearness, turn, height) = (Glide(1), Glide(0), Glide(0))
            stand = nil
        }
        if let left = stand {
            stand = left - dt
            if left <= dt {
                stand = nil
                goBack(over: back)
            }
        }
        nearness.step(dt: dt)
        turn.step(dt: dt)
        height.step(dt: dt)
        direction.camera.push *= nearness.value
        direction.camera.angle = CameraCuts.wrapAngle(direction.camera.angle + turn.value)
        direction.camera.elevation += height.value
    }
}

extension Director {
    /// Answers `drop` on the look that is there and returns whether it is kept: with nothing else
    /// holding the flock, whose shape the act's forces would fight. A drop with no move of its own
    /// (`SongPlan.takesOver`) gets an act even where its draw changes the look.
    mutating func actOnLook(_ drop: SongPlan.Event, base: TuningValues) -> Bool {
        let lever = base.float(.dropActs)
        guard lever > 0 else { return false }
        let beat = clock.beatSeconds
        let seed = trackSeed
        var random = DropActs.stream(drop, seed: seed)
        let draw = random.next()
        let isSwell = drop.found == .swell
        let keeps =
            isSwell
            ? dropMoves.acts.keepsThroughSwell(
                at: clock.beats, swelling: drop.swelling, waits: drop.isHeld, random: &random)
            : DropActs.keeps(drop, draw: draw, lever: lever)
        guard keeps || !drop.takesOver && draw < lever, !field.isActive, !macro.isActive,
            !macro.gathersIntoDrop
        else {
            dropMoves.acts.letGo(over: 2 * beat)
            return isSwell && keeps
        }
        if keeps, playVerb(drop, base: base) { return true }
        let formation = looks.look.formation
        let started = dropMoves.acts.start(
            drop,
            DropActs.Moment(
                size: drop.size, spread: min(max(looks.shape.spread, 0), 1), calm: shown.calm,
                keepsDistance: formation.shapeKind.organicWhole,
                near: min(max(looks.shape.inside, looks.shape.push), 1),
                stands: base.float(.cameraCuts) <= 0,
                steady: base.float(.lookBlend) > 0
                    ? max(
                        SlowChange.steadies.gentle * mildness(drop),
                        keeps ? 0 : SlowChange.steadies.changing) : 0,
                gentle: base.float(.lookBlend) > 0 ? mildness(drop) : 0,
                turnCeiling: base.float(.cameraTurnCeiling), beat: beat),
            at: clock.beats, seed: seed, keeps: keeps, random: &random)
        // The burst's shock would throw apart what a pull draws together.
        dropMoves.shocking = dropMoves.acts.act == .pull
        note("\(drop.description): \(keeps ? "keeps the look" : "acts"), \(started)")
        return keeps
    }

    /// Whether the look is kept through the swells round it from a change for `reason`: only a
    /// swell changes it, once it has been through its own (`DropActs.keptSwells`). A takeover
    /// still ends, and a cut still moves an axis that isn't the formation.
    func staysThroughSwells(_ reason: LookDirector.Reason, base: TuningValues) -> Bool {
        switch reason {
        case .hand, .track, .gather, .cut: return false
        case .section, .burst, .drift, .share, .recall:
            return spoken.holdsLook(sinceLook)
                || base.float(.dropActs) > 0
                    && dropMoves.acts.staysThroughSwells(at: clock.beats)
        }
    }
}
