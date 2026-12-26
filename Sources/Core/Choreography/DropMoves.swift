import Foundation

/// What a planned drop does to the picture besides its burst (99v-a, ADR 0249): one of a few
/// moves, so a drop isn't always the takeover's zoom into a spread flock, which the owner saw
/// as a field of pixels that lingered.
package enum DropMove: String, CaseIterable {
    /// The flock snapped shut into a sphere that the camera closes in on, burst open on the
    /// second beat into the takeover's field (`MacroEvents.zoomBeats`), gone again within
    /// `DropMoves.zoomBeats` onto a dense look (`DropMoves.dense`).
    case zoom
    /// The flock pulled into a tight sphere over a beat, held two bars and let go, the new
    /// look's camera outside the flock and closing in with it (`MacroEvents.compress()`).
    case compress
    /// A cut on the drop's frame to a dense look (`DropMoves.dense`), the camera outside the
    /// flock.
    case cut
    /// The flock thrown into clumps that fly apart over half a beat, held apart to the beat
    /// and slammed back together into one dense mass by the second, then let go a bar on, its
    /// pull snapped so the clumps overshoot and ring (`MacroEvents.compress(_:variant:)`).
    case shatter
    /// The flock packed into a ball of bands whose count jumps on each beat, 2, 3, 5 and 8,
    /// each jump snapping it into the new bands with an overshoot, held two bars.
    case bands
    /// The look eased over a beat to a dense one (`DropMoves.dense`), its form framed from
    /// just outside on its measured reach as a compression's mass is, off center; the drop's
    /// burst starts no shock or scatter in the flock, which would throw it from the form.
    case morph
    /// The flock snapped into a ball that a front travels through from a point on its
    /// surface, ringing behind it, held six beats; the front is the drop's one shock, its
    /// burst's own not started in the flock (`Direction.burstShock`).
    case shockwave

    /// The macro-event's shape that holds the flock through the move, nil for a move that
    /// holds none.
    var holds: MacroEvents.Kind? {
        switch self {
        case .compress, .zoom: .sphere
        case .shatter: .shatter
        case .bands: .bands
        case .shockwave: .shockwave
        case .cut, .morph: nil
        }
    }
}

/// Picks each planned drop's move from a draw of its own, made from the track's seed and the
/// drop's section, so a restart with the same seed plays the same moves, the director's other
/// picks are drawn as without it, and a drop that fires nothing, a fake (`SongPlan.fakes`) or
/// one a seek passed, moves no other drop's draw. A drop's move is kept by its section: a plan
/// made again mid-track, or a drop that fires late out of a rest, plays the move it was given.
/// No move comes twice running.
struct DropMoves {
    /// The beats a bounded zoom's takeover lasts, its gather back included: one bar.
    static let zoomBeats = 4
    /// The looks a cut goes to: the tight ones, whose flock stays packed (spread 0.3 or less
    /// in `LookShape`) and reads as a form, not a diagram. Not the sphere: a field form, its
    /// flock outside the guide drawn dark, it showed two bars on as a few sparse grains.
    static let dense: [Formation] = [.torusKnot, .cells, .shells]
    /// The zoom's weight beside the others', the rare move, and a lesser drop's beside a
    /// largest's; how much more a compression weighs out of a look spread this far, and how
    /// much less a cut or a morph weighs out of a look already dense. The shatter, the bands
    /// and the shockwave weigh 1, as a cut out of a spread look does.
    static let zoomWeight: Float = 0.5
    static let lesserZoom: Float = 0.5
    static let spreadLook: Float = 0.5
    static let compressSpread: Float = 1.5
    static let cutFromDense: Float = 0.5
    /// How much of the frame's half height the gathered mass's measured reach takes as the
    /// camera frames a compression (`CameraFloor.framed`): over 1, so the top and bottom edges
    /// cut it and its limb shows at the sides. The beats the camera eases back out over once it
    /// lets go.
    static let compressFill: Float = 1.15
    static let releaseBeats: Float = 1
    /// The beats of the spring (`Glide`) that brings a drop's framing in, and out, as one move
    /// with an eased start and end.
    static let glideBeats: (into: Float, out: Float) = (0.1, 0.4)
    /// The beats a morph's form is framed for before the camera eases back: its ease and one.
    static let morphFramedBeats: Float = 2
    /// How far across the frame a compression puts the mass's center, in frame halves, drawn
    /// per drop between these either side, so it is never dead center.
    static let compressAim: ClosedRange<Float> = 0.12...0.25

    /// The camera's distance from the flock's center at which a compression's sphere, as the
    /// GPU would measure its reach, takes `compressFill` of the frame's half height through a
    /// vertical field of view `fieldOfView`: the director's own, before the renderer frames
    /// the mass as measured.
    static func compressDistance(fieldOfView: Float) -> Float {
        CameraFloor.least(
            reach: MacroEvents.sphereRadius * cbrt(CameraFloor.reachShare),
            fieldOfView: fieldOfView, fill: compressFill)
    }

    /// How often a drop whose move is a cut jumps the camera out to far on a hard track, a
    /// leaning drawn for each drop.
    static let farShare: Float = 0.5

    /// What the weights read of the moment a drop fires.
    struct Moment {
        /// The drop's size, 1 for the largest.
        var size: Float
        /// The look on screen before the drop's.
        var formation: Formation
        /// Whether a field takeover holds the flock, which a compression would fight.
        var fieldActive: Bool
        /// Whether the next planned drop comes so soon that a compression would still hold the
        /// flock, or have let it go less than a bar before, when it fires.
        var dropSoon = false
        /// Whether a macro-event is gathering into the drop: its gathered shape bursts open on
        /// the drop, which a compression would hold shut instead.
        var gathering = false
    }

    private var picked: [Int: DropMove] = [:]
    private(set) var last: DropMove?
    /// The picks so far, for a corpus run's trace.
    private(set) var count = 0
    /// The clock's beat the bounded zoom's takeover started on, nil with none running.
    var zoomFrom: Int?
    /// Whether a zoom's sphere is held, its takeover to open once it bursts.
    var zoomOpens = false
    /// How far the camera has closed in on a compression, 0 to 1: the sphere's pull as it
    /// gathers and holds, then eased back out.
    var closing: Float = 0
    /// Where the last compression puts the mass across the frame, in frame halves.
    private(set) var aim = SIMD2<Float>.zero
    /// The last drop's draw for its shatter's clumps, its bands' tilt or its shockwave's
    /// start, 0 to 1.
    private(set) var variant: Float = 0
    /// The beats left of a morph's framing, and how far the camera frames its form, 0 to 1,
    /// held through the ease and a beat on and then eased back over `releaseBeats`.
    var morphLeft: Float = 0
    var framing: Float = 0
    /// How far the camera frames the drop's mass, gliding after `closing`'s pull or `framing`.
    var framed = Glide()
    /// Whether the drop this step plays a shockwave or a morph, whose burst starts no shock
    /// or scatter in the flock.
    var shocking = false
    /// A move every drop plays instead of its pick, for the stills that show one move on the
    /// corpus's drops; nil, as the app always has it, to pick.
    var forced: DropMove?
    /// What a drop does to the look on screen where it keeps it (ADR 0543).
    var acts = DropActs()
    /// The spin the flock keeps from what hits it (ADR 0546).
    var momentum = Momentum()
    /// What the swell sounds like (ADR 0550).
    var sound = SwellSound()
    /// What hits leave in the shape (ADR 0551).
    var memory = ShapeMemory()
    /// What one does to it in place of an act (ADR 0546).
    var verbs = DropVerbs()
    /// How far answers wait for the turn of the track's cycle (ADR 0545).
    var turns = TurnHold()
    private var seed: UInt32

    init(seed: UInt32) {
        self.seed = seed
    }

    /// The draw that picks the move of the drop opening `section`.
    func draw(_ section: Int) -> Float {
        var random = SeededRandom(
            seed: seed ^ 0x0249_D209 ^ (UInt32(truncatingIfNeeded: section) &* 0x85EB_CA6B))
        return random.next()
    }

    /// Whether the cut of the drop opening `section` jumps the camera out to far, from a stream
    /// of its own, so no other draw changes with it.
    func opensFar(_ section: Int) -> Bool {
        var random = SeededRandom(
            seed: seed ^ 0x0365_FA12 ^ (UInt32(truncatingIfNeeded: section) &* 0x85EB_CA6B))
        return random.next() < Self.farShare
    }

    /// A new track: no move picked yet, and a `seed` starts the stream over. A compression's
    /// camera eases back out as the pull does (`MacroEvents.startTrack`), so it doesn't jump;
    /// a morph's framing ends, as on a seek.
    mutating func startTrack(seed: UInt32?) {
        if let seed { self.seed = seed }
        (picked, last, zoomFrom, zoomOpens) = ([:], nil, nil, false)
        acts.startTrack()
        turns = TurnHold()
        verbs.startTrack()
        momentum.startTrack(seed: self.seed)
        sound.startTrack(seed: self.seed)
        memory.startTrack(seed: self.seed)
        sought()
    }

    /// A seek: a morph's framing belongs to its drop's place, so it ends here.
    mutating func sought() {
        (morphLeft, framing) = (0, 0)
        if closing <= 0.001 { framed = Glide() }
        acts.sought()
    }

    /// Draws where `drop`'s compression puts the mass, from its own stream, so the moves'
    /// picks don't change with it, and then the shatter's or the bands' variant.
    mutating func drawAim(for drop: SongPlan.Event) {
        let section = UInt32(truncatingIfNeeded: drop.key)
        var random = SeededRandom(seed: seed ^ (section &* 0x9E37_79B1))
        let (least, most) = (Self.compressAim.lowerBound, Self.compressAim.upperBound)
        let size = least + (most - least) * random.next()
        aim = SIMD2(random.next() < 0.5 ? -size : size, 0)
        variant = random.next()
    }

    /// How likely `move` is at `moment`.
    static func weight(_ move: DropMove, _ moment: Moment) -> Float {
        switch move {
        case .zoom:
            // Its sphere can't snap shut over a field takeover's hold or a macro-event's
            // gathered shape, and without it the zoom is the field of grain.
            moment.fieldActive || moment.gathering
                ? 0 : zoomWeight * (moment.size >= 1 ? 1 : lesserZoom)
        case .compress, .shatter, .bands, .shockwave:
            // Each holds the flock in a macro-event's shape, which a field takeover, the next
            // drop or a macro-event gathering into this one would fight.
            moment.fieldActive || moment.dropSoon || moment.gathering
                ? 0
                : move != .compress
                    ? 1
                    : LookShape.of(.start.with(moment.formation)).spread >= spreadLook
                        ? compressSpread : 1
        case .cut: dense.contains(moment.formation) ? cutFromDense : 1
        case .morph:
            // A field takeover holds the flock off any form for the morph's beat: the cut alone
            // answers a drop there.
            moment.fieldActive ? 0 : dense.contains(moment.formation) ? cutFromDense : 1
        }
    }

    /// The move for `drop` at `moment`: the one its section has, else a new pick, never the
    /// last drop's.
    mutating func pick(for drop: SongPlan.Event, at moment: Moment) -> DropMove {
        if let kept = picked[drop.key] { return kept }
        if let forced {
            picked[drop.key] = forced
            (last, count) = (forced, count + 1)
            return forced
        }
        let choices = DropMove.allCases.filter { $0 != last }.map { ($0, Self.weight($0, moment)) }
        var left = draw(drop.key) * choices.reduce(0) { $0 + $1.1 }
        // With every other move unable to run, the cut comes again.
        var move = choices.last { $0.1 > 0 }?.0 ?? .cut
        for (choice, weight) in choices where weight > 0 {
            if left < weight {
                move = choice
                break
            }
            left -= weight
        }
        picked[drop.key] = move
        (last, count) = (move, count + 1)
        return move
    }
}

extension Look {
    /// This look with `formation`.
    fileprivate func with(_ formation: Formation) -> Look {
        var look = self
        look.formation = formation
        return look
    }
}

extension Director {
    /// A planned drop's change of look, eased over `seconds`, and its move: none for a drop
    /// nothing built up to or on bars that aren't sure, which bursts into a look that isn't
    /// a takeover (`SongPlan.takesOver`).
    mutating func playDrop(_ drop: SongPlan.Event, over seconds: Float, base: TuningValues) {
        let slowly = base.float(.lookBlend) > 0 && mildness(drop) >= DropActs.unshocked
        defer { if slowly { dropMoves.shocking = true } }
        if landsOn(drop) || actOnLook(drop, base: base) { return }
        guard drop.takesOver else {
            let why = drop.buildUp == nil ? "nothing built up to it" : "no sure bar"
            note("\(drop.description): no takeover, \(why)")
            changeForBurst(over: seconds, base: base, takeover: false)
            return
        }
        let next = plan?.events.first { $0.isDrop && $0.seconds > drop.seconds }
        let room = plan.map {
            $0.seconds(ofBeats: Double(MacroEvents.compressBeats) + Double(Self.barBeats))
        }
        let move = dropMoves.pick(
            for: drop,
            at: DropMoves.Moment(
                size: drop.size, formation: looks.look.formation, fieldActive: field.isActive,
                dropSoon: next.map { $0.seconds - drop.seconds < room ?? 0 } == true,
                gathering: macro.gathersIntoDrop))
        note("\(drop.description): drop move \(move.rawValue)")
        // A zoom holds its sphere unless a field takeover holds the flock, or a macro-event's
        // gathered shape bursts open on the drop itself.
        let holds =
            move == .zoom && (field.isActive || macro.gathersIntoDrop) ? nil : move.holds
        // A plan made again mid-track can bring a drop inside a compression's hold: its move
        // takes the frame, so the compression lets go, as at its hold's end.
        if holds == nil, macro.isCompressing { note(macro.letGo()) }
        switch move {
        case .zoom where holds != nil:
            // Dense from the drop: the flock snapped into a sphere the camera closes in on,
            // as a compression's, which bursts open into the takeover's field on the second
            // beat (`stepDropMove`). The takeover's spread would loosen it while it is held.
            changeLook(
                .burst, over: seconds, base: base, takeover: false, outside: true, massed: true)
            dropMoves.drawAim(for: drop)
            dropMoves.zoomOpens = true
            note(macro.compress(zoom: true))
        case .zoom:
            changeLook(.burst, over: seconds, base: base, takeover: true)
            dropMoves.zoomFrom = looks.look.formation == .takeover ? lookBeat : nil
        case .compress, .shatter, .bands, .shockwave:
            changeLook(
                .burst, over: seconds, base: base, takeover: false, outside: true, massed: true)
            dropMoves.drawAim(for: drop)
            // This hold isn't a zoom's: a zoom it arrives inside opens no takeover at its end.
            dropMoves.zoomOpens = false
            dropMoves.shocking = move == .shockwave
            note(macro.compress(move.holds ?? .sphere, variant: dropMoves.variant))
        case .cut:
            changeLook(
                .burst, over: 0, base: base, takeover: false, among: DropMoves.dense,
                outside: true)
            // By the track's own hardness: out of a breakdown the camera's tier and the shown
            // traits are still easing back to it.
            let traits = character.traits
            cuts.dropJumps =
                dropMoves.opensFar(drop.key)
                && CameraCuts.cuts(hardness: traits.hardness, calm: traits.calm)
        case .morph:
            changeLook(
                .burst, over: clock.beatSeconds, base: base, takeover: false,
                among: DropMoves.dense, outside: true, massed: true)
            dropMoves.drawAim(for: drop)
            (dropMoves.morphLeft, dropMoves.framing, dropMoves.shocking) =
                (DropMoves.morphFramedBeats, 1, true)
        }
    }

    /// A drop's move in a step's finished `direction`, over `dt` of a beat `beat` long: the
    /// camera closing in on a compression with its sphere's pull, framing the gathered mass
    /// large and off center (`CameraFloor.framed`), and easing back out over
    /// `DropMoves.releaseBeats` once it lets go, a field form's treatment giving way meanwhile;
    /// a morph's form framed the same way, since the look's own camera stood inside the flock or
    /// at its edge for two beats on 06's two drops; a shockwave's or a morph's drop starting no burst
    /// shock of its own.
    mutating func stepDropMove(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        dropMoves.acts.step(&direction, dt: dt)
        dropMoves.verbs.step(
            &direction, drain: min(base.float(.lightDrain), 1), dt: dt)
        dropMoves.turns.apply(&direction, build: build.value)
        if dropMoves.shocking {
            direction.burstShock = false
            dropMoves.shocking = false
        }
        if dropMoves.morphLeft > 0 {
            dropMoves.morphLeft -= dt / beat
        } else {
            dropMoves.framing -=
                dropMoves.framing * SongCues.share(dt, DropMoves.releaseBeats * beat)
        }
        if dropMoves.zoomOpens && !macro.isCompressing {
            // A zoom's sphere burst at its hold's end: its takeover opens, and is gone a bar
            // on. A seek or the next drop cut the hold short, and it doesn't.
            dropMoves.zoomOpens = false
            if macro.heldOut {
                changeLook(.burst, over: beat, base: base, takeover: true)
                dropMoves.zoomFrom = looks.look.formation == .takeover ? lookBeat : nil
            }
        }
        if macro.isCompressing {
            dropMoves.closing = direction.macro.weight
        } else {
            dropMoves.closing -=
                dropMoves.closing * SongCues.share(dt, DropMoves.releaseBeats * beat)
        }
        let holds: Float =
            macro.isCompressing ? direction.macro.weight : dropMoves.morphLeft > 0 ? 1 : 0
        let glide = DropMoves.glideBeats
        dropMoves.framed.step(
            to: holds, over: (holds > dropMoves.framed.value ? glide.into : glide.out) * beat,
            dt: dt)
        let framed = dropMoves.framed.value
        if framed > 0.001 {
            direction.compression = framed
            direction.compressionAim = dropMoves.aim * framed
        }
        if dropMoves.closing > 0.001 {
            let wanted = DropMoves.compressDistance(fieldOfView: direction.fieldOfView)
            let now = CameraFraming.distance(of: direction, base: base)
            let nearer = min(wanted / max(now, 1e-3), 1)
            direction.camera.distance *= 1 + (nearer - 1) * framed
            // The floor frames the flock's reach eased over seconds, so it would hold the
            // camera back to the spread flock's; it gives way as the formations seen from
            // inside make it, and the renderer frames the mass on its reach as measured.
            let within = direction.look.shape.within
            direction.look.shape.within = within + (1 - within) * framed
            // A shape lights the particles it holds, or a field form the flock it doesn't, for
            // a share of the flock spread over it, and the sphere holds all of it: two stills
            // drew it dim. The look's shapes give way while it is compressed, and come back
            // as the flock bursts out into them.
            let open = 1 - dropMoves.closing
            direction.shapeOrganic.a.x *= open
            direction.look.shape.shapes.first.weight *= open
            direction.look.shape.shapes.second.weight *= open
        }
    }

    /// Whether the bounded zoom's takeover gathers back on the beat `count`, so it is gone by
    /// `DropMoves.zoomBeats` after the drop.
    func zoomEnds(at count: Int) -> Bool {
        guard let from = dropMoves.zoomFrom, from == lookBeat else { return false }
        return count - from >= DropMoves.zoomBeats - Int(Self.gatherBeats)
    }
}
