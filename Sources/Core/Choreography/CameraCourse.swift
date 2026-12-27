import Foundation
import simd

/// Where the camera goes next (ADR 0561, plan entry 4x). The beat patterns, the phrases and the
/// sections say when it moves, as before; this says where to, in place of an even draw among the
/// views and of the ease back to one height and distance after a run of cuts. The owner: "i want to
/// make sure the journey is an emergent property, and we don't always treat every song as the same
/// pattern".
///
/// So there is no route: each destination is drawn on its own from the ones the old draw could have
/// taken, or near them, weighed by the last few (a side, a height and a distance just seen weigh less),
/// by the leanings the track drew for itself (low or high, near or far, wide turns or small ones, a
/// camera that stays or one that roams), and by the part (a loud one nearer and wider, a quiet one
/// farther and less). Staying is one of the choices where a move is eased. A lean is a weight, so any
/// track can still surprise.
struct CameraCourse {
    /// A place the camera may stand: the move layer's angle and elevation, in radians, and what the
    /// look's distance is multiplied by.
    struct Place: Equatable {
        var angle: Float
        var elevation: Float
        var distance: Float

        var way: SIMD3<Float> {
            SIMD3(cos(elevation) * sin(angle), sin(elevation), cos(elevation) * cos(angle))
        }

        /// How unlike `other` it is: the way there, and the distance's share.
        func isFar(from other: Place) -> Float {
            simd_length(way - other.way) + abs(distance / other.distance - 1)
        }
    }

    /// An eased move to a place: its turn, and the elevation and distance it ends at.
    struct Move: Equatable {
        var turn: Float
        var elevation: Float
        var distance: Float
    }

    /// What a track leans to, each drawn once.
    struct Leanings: Equatable {
        /// The height it favors, as the sine of the elevation, and how near, -1 far to 1 near.
        var height: Float
        var near: Float
        /// How wide its turns are, 0 small to 1 round to the other side, and how readily it stays.
        var roams: Float
        var stays: Float

        init(_ random: inout SeededRandom) {
            height = BoundOutline.within(-0.5...0.75, random.next())
            near = BoundOutline.within(-1...1, random.next())
            roams = random.next()
            stays = BoundOutline.within(0.1...0.6, random.next())
        }
    }

    /// The powers of e by which the leanings weigh: a height a whole sine off the favored one, a
    /// distance at either end of its range, and a turn at the other end from the favored.
    static let heightWeight: Float = 1.6
    static let nearWeight: Float = 0.9
    static let turnWeight: Float = 1.2
    /// How far the part's energy moves the nearness and the turn's width, either way of the middle.
    static let energyNear: Float = 0.7
    static let energyRoams: Float = 0.3
    /// The last places kept, how much of a place's weight one just like it takes, how much of that
    /// each older one keeps, and how near alike is: radians of turn, and as a share of the distance.
    static let kept = 5
    static let takes: Float = 0.85
    static let fades: Float = 0.75
    /// How many times its weight more a place like one of them gets in a loop that holds.
    static let returns: Float = 10
    static let alikeTurn: Float = 0.7
    static let alikeNear: Float = 0.25
    /// The candidates drawn where no shape's views say where it reads from.
    static let candidates = 8
    /// The heights and distances an eased move reaches there, wider than the old draw's, and on
    /// calm music.
    static let elevations: ClosedRange<Float> = -0.6...0.95
    static let distances: ClosedRange<Float> = 0.7...1.35
    static let turns: ClosedRange<Float> = 0.12...0.85
    static let calmShare: Float = 0.45
    /// The seconds over which a stay grows unlikely.
    static let staySeconds: Float = 24
    /// The mean speed an eased move turns at, at most, in a quiet part and a loud one, in radians a
    /// second.
    static let speeds: ClosedRange<Float> = 0.25...0.45
    /// How steeply a turn too wide for the seconds an eased move has weighs less, as the power of e a
    /// turn twice as wide loses.
    static let hurried: Float = 3
    static let salt: UInt32 = 0x0561_C0A5

    private(set) var leanings: Leanings
    private(set) var recent: [Place] = []
    private var random: SeededRandom
    /// How far the destinations are this one's, 0 to 1 (Camera Explore): 0 leaves the old draws.
    var share: Float = 0
    /// The part's energy, 0 to 1, and the seconds since the camera last set off.
    var energy: Float = 0.5
    var since: Float = 0
    /// How far the music is wild enough for the camera's quickest moves, 0 to 1: a break's jumps, the
    /// micro-cuts and a sequence's quick turns. By the part's energy, or drums that play alone. The
    /// owner, round 27, on a breakdown: "probably don't want a camera that jerky, unless maybe we can
    /// refine it and save it for a really crazy section (drum break, drop, etc)".
    var wild: Float = 1
    static let wildEnergies: ClosedRange<Float> = 0.5...0.85
    /// How far a loop holds, 0 to 1 (`LoopCuts.hold`): the places just seen come to weigh more, not
    /// less, all but the one the camera stands at.
    var pull: Float = 0

    init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ Self.salt)
        leanings = Leanings(&random)
    }

    /// Whether this destination is the course's to pick; at a share of 0 nothing is drawn.
    mutating func takes() -> Bool { share > 0 && (share >= 1 || random.next() < share) }

    /// Whether an eased move is left out and the camera stays: the readier the track is to, the
    /// better the view (`good`, 0 to 1), and the less long it has stood there.
    mutating func stays(good: Float) -> Bool {
        let chance = leanings.stays * (0.6 + 0.8 * good) * (1.2 - 0.6 * energy)
        return random.next() < chance * exp(-since / Self.staySeconds)
    }

    /// A place's weight, moving there from `from`.
    func weight(_ place: Place, from: Place) -> Float {
        let nearness = (1 - place.distance) / 0.35
        let near = leanings.near + Self.energyNear * (2 * energy - 1)
        let turn = acos(min(max(simd_dot(place.way, from.way), -1), 1)) / .pi
        let roams = leanings.roams + Self.energyRoams * (2 * energy - 1)
        var weight = exp(
            -Self.heightWeight * abs(sin(place.elevation) - leanings.height)
                + Self.nearWeight * near * min(max(nearness, -1), 1)
                - Self.turnWeight * abs(turn - min(max(roams, 0), 1)))
        var age: Float = 1
        for (back, last) in recent.reversed().enumerated() {
            let turned = acos(min(max(simd_dot(place.way, last.way), -1), 1)) / Self.alikeTurn
            let nearer = (place.distance / last.distance - 1) / Self.alikeNear
            let held = back == 0 ? 0 : pull
            let gives = Self.returns * held - Self.takes * (1 - held)
            weight *= 1 + gives * age * exp(-turned * turned - nearer * nearer)
            age *= Self.fades
        }
        return weight
    }

    /// The index of the place to go to from `from`, drawn by weight; an eased move has `seconds` to
    /// get there, and a cut none.
    mutating func pick(_ places: [Place], from: Place, over seconds: Float? = nil) -> Int {
        let weights = places.map { place -> Float in
            guard let seconds else { return weight(place, from: from) }
            let turn = acos(min(max(simd_dot(place.way, from.way), -1), 1))
            let most = BoundOutline.within(Self.speeds, energy) * max(seconds, 0.1)
            return weight(place, from: from) * exp(-Self.hurried * max(turn / most - 1, 0))
        }
        var left = random.next() * weights.reduce(0, +)
        for (index, weight) in weights.enumerated() {
            left -= weight
            if left <= 0 { return index }
        }
        return places.count - 1
    }

    /// A free place to move to from `from` on music `calm`, 0 to 1, its height leaned by `register`
    /// to the melody's as the old draw's is, and its distance by `view` to an instrument's.
    mutating func roam(
        from: Place, calm: Float, register: Float, view: Float, over seconds: Float
    ) -> Place {
        let reach = 1 + (Self.calmShare - 1) * calm
        var places: [Place] = []
        for _ in 0..<Self.candidates {
            let turn = BoundOutline.within(Self.turns, random.next()) * .pi * reach
            let side: Float = random.next() < 0.5 ? 1 : -1
            let height = CameraCuts.leaned(random.next() * 2 - 1, to: register)
            let near = random.next()
            let suited: Float = view > 0 ? 0 : 1
            let distance = BoundOutline.within(
                Self.distances, near + CameraCuts.viewShare * abs(view) * (suited - near))
            places.append(
                Place(
                    angle: from.angle + side * turn,
                    elevation: reach * BoundOutline.within(Self.elevations, 0.5 + 0.5 * height),
                    distance: 1 + (distance - 1) * reach))
        }
        return places[pick(places, from: from, over: seconds)]
    }

    /// Where a jump to no shape's view lands: `old`, or the course's pick of as many `drawn` alike.
    mutating func jumped(
        or old: Place, from: Place, _ drawn: (inout SeededRandom) -> Place
    ) -> Place {
        guard takes() else { return old }
        let places = (0..<Self.candidates).map { _ in drawn(&random) }
        return places[pick(places, from: from)]
    }

    /// `seconds`, an eased move's length, lengthened for a wide turn so it goes no faster than an
    /// unhurried one does, up to the pace's most: quicker in a loud part.
    func unhurried(_ seconds: Float, turn: Float, climb: Float) -> Float {
        guard share > 0 else { return seconds }
        let turn = simd_length(SIMD2(turn, climb))
        let speed = BoundOutline.within(Self.speeds, energy)
        return max(seconds, min(turn / speed, CameraPace.most))
    }

    /// `wild` for a part of `energy` in which the drums play alone as far as `solo`.
    static func wild(_ energy: Float, solo: Float) -> Float {
        max(TrackCharacter.smooth(energy, wildEnergies), min(max(solo, 0), 1))
    }

    /// The camera set off for `place`.
    mutating func went(_ place: Place) {
        recent.append(place)
        if recent.count > Self.kept { recent.removeFirst() }
        since = 0
    }
}

extension CameraCuts {
    /// The distances over which a shot counts as close, and the seconds an eased one takes to.
    static let closeDistances: ClosedRange<Float> = 0.72...0.92
    static let closeSeconds: Float = 1.5

    /// Follows whether the shot is a close one of a hard edge, which a cut lands on at once; a look
    /// still new or mingling (no `edge` yet) counts as the last one did.
    mutating func stepClose(edge: Bool?, dt: Float) {
        if let edge { hasEdge = edge }
        let near = 1 - TrackCharacter.smooth(cutDistance, Self.closeDistances)
        let wanted = hasEdge ? near * min(course.share, 1) : 0
        let share = frame.cut ? 1 : SongCues.share(dt, Self.closeSeconds)
        frame.close += (wanted - frame.close) * share
        if wanted == 0, frame.close < 1e-4 { frame.close = 0 }
    }

    /// The seconds over which a build's push comes back as a drop trades a figure read whole for
    /// another look, or goes: in one frame it moved the camera by a sixth of its distance.
    static let wholeSeconds: Float = 1

    /// How long the push takes to follow a build, which lets go of it from one frame to the next.
    static let pushingSeconds: Float = 0.2

    /// The distance's factor across a build (`built`) and its quickening toward a drop.
    mutating func builtPush(_ moment: Moment, dt: Float) -> Float {
        quickening +=
            (Self.quickened(moment) - quickening) * SongCues.share(dt, moment.beatSeconds)
        guard course.share > 0 else {
            pushing = nil
            return Self.built(moment) - Self.quickenPush * quickening
        }
        let whole: Float = moment.formation.shapeKind.organicWhole ? 1 : 0
        wholeness += (whole - wholeness) * SongCues.share(dt, Self.wholeSeconds)
        let push =
            1 - Self.buildPush * min(max(moment.preparation, 0), 1) * (1 - wholeness)
            - Self.quickenPush * quickening
        var pushed = pushing ?? Glide(value: push)
        pushed.step(to: push, over: Self.pushingSeconds, dt: dt)
        pushing = pushed
        return pushed.value
    }

    /// The distance's factor across a build: it closes in by `buildPush` with the director's
    /// preparation for the planned event, which eases in over the build and lets go over a
    /// beat after its drop. A figure read whole keeps its one distance (ADR 0302), so the push
    /// never puts the camera inside it.
    static func built(_ moment: Moment) -> Float {
        guard !moment.formation.shapeKind.organicWhole else { return 1 }
        return 1 - buildPush * min(max(moment.preparation, 0), 1)
    }

    /// How far the push has quickened toward the planned drop `moment` prepares for, 0 to 1:
    /// 0 with none, on a figure read whole and on calm music.
    static func quickened(_ moment: Moment) -> Float {
        guard let toDrop = moment.leads.toDrop, !moment.formation.shapeKind.organicWhole
        else { return 0 }
        let into = min(max(1 - toDrop / quickenBeats, 0), 1)
        return into * into * min(max(moment.preparation, 0), 1)
            * (1 - TrackCharacter.smooth(moment.calm, Ambience.calmRange))
    }

    /// Where the move layer stands now.
    var standing: CameraCourse.Place {
        CameraCourse.Place(
            angle: frame.angle, elevation: frame.elevation, distance: cutDistance)
    }

    /// The course's pick of `shots` about `axis`, for a cut, or an eased move of `seconds`.
    mutating func coursed(
        _ shots: [CameraShot], axis: SIMD3<Float>, over seconds: Float?
    ) -> CameraShot {
        let places = shots.map { shot in
            let (angle, elevation) = Self.angles(shot, axis: axis)
            return CameraCourse.Place(
                angle: angle, elevation: elevation, distance: shot.distance)
        }
        if let recalled = recalled(places, over: seconds) { return shots[recalled] }
        return shots[course.pick(places, from: standing, over: seconds)]
    }

    /// The course's free destination for an eased move of `seconds`, or as long as the pace lets it
    /// be with none, or nil to stay; `old` where the course leaves it.
    mutating func roamed(
        or old: CameraCourse.Move, calm: Float, mayStay: Bool, over seconds: Float = CameraPace.most
    ) -> CameraCourse.Move? {
        guard course.takes() else { return old }
        if seconds >= CameraPace.most, let move = memory.take() { return move }
        if mayStay, course.stays(good: goodView) { return nil }
        let place = course.roam(
            from: standing, calm: TrackCharacter.smooth(calm, Ambience.calmRange),
            register: registerLean, view: viewLean, over: seconds)
        return CameraCourse.Move(
            turn: place.angle - frame.angle, elevation: place.elevation, distance: place.distance)
    }

    /// `seconds` for an eased move of `turn` to `elevation`, lengthened as the course asks.
    func unhurried(_ seconds: Float, turn: Float, to elevation: Float) -> Float {
        let whole = course.unhurried(seconds, turn: turn, climb: elevation - frame.elevation)
        return memory.last == nil ? whole : min(whole * memory.lengthens, CameraPace.most)
    }

    /// The turn and the elevation of an eased move to `shot`. From past the top, where the frame's
    /// elevation is over a quarter turn, the same way back has two pairs of angles, and the one that
    /// stays past it is often a third of a turn nearer; a form with an up of its own is still
    /// brought upright.
    func turned(to shot: CameraShot, moment: Moment) -> (turn: Float, elevation: Float) {
        let (angle, elevation) = Self.angles(shot, axis: moment.axis)
        let turn = Self.wrapAngle(angle - frame.angle)
        guard course.share > 0, !CameraRare.standsUp(moment.formation) else {
            return (turn, elevation)
        }
        let over = Self.wrapAngle(turn + .pi)
        let past = (elevation < 0 ? -1 : 1) * Float.pi - elevation
        func far(_ turn: Float, _ elevation: Float) -> Float {
            simd_length(SIMD2(turn, elevation - frame.elevation))
        }
        return far(over, past) < far(turn, elevation) ? (over, past) : (turn, elevation)
    }

    /// The fastest an eased step of a sequence turns, in radians a second, where the music isn't wild
    /// and where it is wholly so (`CameraCourse.wild`).
    static let whips: ClosedRange<Float> = 0.7...2.2

    /// The least seconds of a sequence's eased step: more than `seconds` where so wide a turn would whip
    /// the view, so it arrives on a later beat. Cuts and the smaller turns keep their beats.
    func unwhipped(_ seconds: Float, turn: Float, to elevation: Float) -> Float {
        guard course.share > 0 else { return seconds }
        let far = simd_length(SIMD2(turn, elevation - frame.elevation))
        let fastest = BoundOutline.within(Self.whips, course.wild)
        return max(
            seconds, ShotMove.leastSeconds(turn: far, fastest: fastest, ceiling: .infinity, bar: 1))
    }

    /// Whether a sequence's last eased step, which `unwhipped` lengthened, still has a beat or more of
    /// its way to go as the next, `seconds` long, is due. It goes on to its end, and that one is left
    /// out, or it would bend a turn halfway.
    func isFinishing(within seconds: Float) -> Bool {
        guard let tween else { return false }
        let left = tween.duration - tween.elapsed
        return left > 0.5 * timing.beatSeconds && left < 1.5 * seconds
    }

    /// Notes that the camera set off by `turn` for `elevation` and `distance`, which the memory keeps
    /// where it was `chosen` and not a path's run-out.
    mutating func setsOff(
        turn: Float, to elevation: Float, _ distance: Float, chosen: Bool
    ) {
        course.went(
            CameraCourse.Place(
                angle: frame.angle + turn, elevation: elevation, distance: distance))
        guard chosen else { return }
        memory.noted(
            CameraCourse.Move(turn: turn, elevation: elevation, distance: distance))
    }

    /// Notes that a cut from `before` landed where the camera stands.
    mutating func landed(from before: CameraCourse.Place) {
        course.went(standing)
        memory.noted(
            CameraCourse.Move(
                turn: Self.wrapAngle(frame.angle - before.angle), elevation: frame.elevation,
                distance: cutDistance))
    }

    /// How good a view there is to stay on, 0 to 1: a hard edge, or something it looks at.
    var goodView: Float {
        (timing.edge == true ? 0.6 : 0) + (subject.shown.share > 0 ? 0.4 : 0)
    }
}
