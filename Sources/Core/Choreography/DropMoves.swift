import Foundation

/// What a planned drop does to the picture besides its burst (99v-a, ADR 0249): one of a few
/// moves, so a drop isn't always the takeover's zoom into a spread flock, which the owner saw
/// as a field of pixels that lingered.
package enum DropMove: String, CaseIterable {
    /// The takeover's zoom into the spread flock, gone again within `DropMoves.zoomBeats`
    /// onto a dense look (`DropMoves.dense`).
    case zoom
    /// The flock pulled into a tight sphere over a beat, held two bars and let go, the new
    /// look's camera outside the flock and closing in with it (`MacroEvents.compress()`).
    case compress
    /// A cut on the drop's frame to a dense look (`DropMoves.dense`), the camera outside the
    /// flock.
    case cut
}

/// Picks each planned drop's move from a seeded stream of its own, so a restart with the same
/// seed plays the same moves and the director's other picks are drawn as without it. A drop's
/// move is kept by its section: a plan made again mid-track, or a drop that fires late out of
/// a rest, plays the move it was given. No move comes twice running.
struct DropMoves {
    /// The beats a bounded zoom's takeover lasts, its gather back included: one bar.
    static let zoomBeats = 4
    /// The looks a cut goes to: the tight ones, whose flock stays packed (spread 0.3 or less
    /// in `LookShape`) and reads as a form, not a diagram. Not the sphere: a field form, its
    /// flock outside the guide drawn dark, it showed two bars on as a few sparse grains.
    static let dense: [Formation] = [.torusKnot, .cells, .shells]
    /// The zoom's weight beside the others', the rare move, and a lesser drop's beside a
    /// largest's; how much more a compression weighs out of a look spread this far, and how
    /// much less a cut weighs out of a look already dense.
    static let zoomWeight: Float = 0.5
    static let lesserZoom: Float = 0.5
    static let spreadLook: Float = 0.5
    static let compressSpread: Float = 1.5
    static let cutFromDense: Float = 0.5
    /// How much of a 16:9 frame's half width a compression's sphere takes as the camera closes
    /// in on it, the frame's aspect, and the beats the camera eases back out over once it lets
    /// go. Over 1, so the mass runs past every edge of the widest frame.
    static let compressFill: Float = 1.2
    static let frameAspect: Float = 16 / 9
    static let releaseBeats: Float = 1

    /// The camera's distance from the flock's center at which a compression's sphere takes
    /// `compressFill` of the frame's half width, through a vertical field of view
    /// `fieldOfView`.
    static func compressDistance(fieldOfView: Float) -> Float {
        let half = compressFill * frameAspect * tan(fieldOfView / 2)
        return MacroEvents.sphereRadius / sin(atan(half))
    }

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

    private var random: SeededRandom
    private var picked: [Int: DropMove] = [:]
    private(set) var last: DropMove?
    /// The picks so far, for a corpus run's trace.
    private(set) var count = 0
    /// The clock's beat the bounded zoom's takeover started on, nil with none running.
    var zoomFrom: Int?
    /// How far the camera has closed in on a compression, 0 to 1: the sphere's pull as it
    /// gathers and holds, then eased back out.
    var closing: Float = 0

    init(seed: UInt32) {
        random = Self.stream(seed)
    }

    private static func stream(_ seed: UInt32) -> SeededRandom {
        SeededRandom(seed: seed ^ 0x0249_D209)
    }

    /// A new track: no move picked yet, and a `seed` starts the stream over.
    mutating func startTrack(seed: UInt32?) {
        if let seed { random = Self.stream(seed) }
        (picked, last, zoomFrom, closing) = ([:], nil, nil, 0)
    }

    /// How likely `move` is at `moment`.
    static func weight(_ move: DropMove, _ moment: Moment) -> Float {
        switch move {
        case .zoom: zoomWeight * (moment.size >= 1 ? 1 : lesserZoom)
        case .compress:
            moment.fieldActive || moment.dropSoon || moment.gathering
                ? 0
                : LookShape.of(.start.with(moment.formation)).spread >= spreadLook
                    ? compressSpread : 1
        case .cut: dense.contains(moment.formation) ? cutFromDense : 1
        }
    }

    /// The move for `drop` at `moment`: the one its section has, else a new pick, never the
    /// last drop's.
    mutating func pick(for drop: SongPlan.Event, at moment: Moment) -> DropMove {
        if let kept = picked[drop.section] { return kept }
        let choices = DropMove.allCases.filter { $0 != last }.map { ($0, Self.weight($0, moment)) }
        var left = random.next() * choices.reduce(0) { $0 + $1.1 }
        var move = choices.last { $0.1 > 0 }!.0
        for (choice, weight) in choices where weight > 0 {
            if left < weight {
                move = choice
                break
            }
            left -= weight
        }
        picked[drop.section] = move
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
        guard drop.takesOver else {
            let why = drop.buildUp == nil ? "nothing built up to it" : "no sure bar"
            note("\(drop.description): no takeover, \(why)")
            changeLook(.burst, over: seconds, base: base, takeover: false)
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
        // A plan made again mid-track can bring a drop inside a compression's hold: its move
        // takes the frame, so the compression lets go, as at its hold's end.
        if move != .compress, macro.isCompressing { note(macro.letGo()) }
        switch move {
        case .zoom:
            changeLook(.burst, over: seconds, base: base, takeover: true)
            dropMoves.zoomFrom = looks.look.formation == .takeover ? lookBeat : nil
        case .compress:
            changeLook(.burst, over: seconds, base: base, takeover: false, outside: true)
            note(macro.compress())
        case .cut:
            changeLook(
                .burst, over: 0, base: base, takeover: false, among: DropMoves.dense,
                outside: true)
        }
    }

    /// A drop's move in a step's finished `direction`, over `dt` of a beat `beat` long: the
    /// camera closing in on a compression with its sphere's pull, so the mass overfills the
    /// frame, the camera floor giving way to it, and easing back out over
    /// `DropMoves.releaseBeats` once it lets go, a field form's treatment giving way meanwhile.
    mutating func stepDropMove(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        if macro.isCompressing {
            dropMoves.closing = direction.macro.weight
        } else {
            dropMoves.closing -=
                dropMoves.closing * SongCues.share(dt, DropMoves.releaseBeats * beat)
        }
        if dropMoves.closing > 0.001 {
            let wanted = DropMoves.compressDistance(fieldOfView: direction.fieldOfView)
            let now = CameraFraming.distance(of: direction, base: base)
            let nearer = min(wanted / max(now, 1e-3), 1)
            direction.camera.distance *= 1 + (nearer - 1) * dropMoves.closing
            // The floor frames the flock's reach as the GPU measured it, eased over seconds,
            // so it would hold the camera back to the spread flock's; it gives way as the
            // formations seen from inside make it.
            let within = direction.look.shape.within
            direction.look.shape.within = within + (1 - within) * dropMoves.closing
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
