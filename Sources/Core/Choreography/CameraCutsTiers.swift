import Foundation

/// The camera's medium and calm tiers (99v2d, ADR 0317), beside `CameraCuts`' hard one.
extension CameraCuts {
    /// For a track's first seconds the tier follows the music as shown, which is still easing
    /// from the last track's (by a share of e a 2 s, so 98% of the way after 8 s); after them
    /// it changes only at a section's start.
    static let settleSeconds: Float = 8
    /// The seconds over which the move eases to rest when the calm path ends.
    static let pathSettleSeconds: Float = 2

    /// The tier for this step: the music's in a track's first `settleSeconds`; after that the
    /// tier it was in, changed past the hysteresis band (`CameraTier.next`) at a section's
    /// start of the map, or on a track with no map at a phrase's downbeat, and whenever the
    /// part's hardness crosses up into a harder tier, as when the kick comes in mid-section
    /// (ADR 0458): a softer tier waits for the next section.
    mutating func decideTier(_ moment: Moment, dt: Float) -> CameraTier {
        tierSeconds += dt
        let heard = CameraTier(hardness: moment.hardness, calm: moment.calm)
        guard let current = tier, tierSeconds >= Self.settleSeconds else {
            tier = heard
            return heard
        }
        if moment.sectionStart { sawSection = true }
        let next = current.next(hardness: moment.hardness, calm: moment.calm)
        if moment.sectionStart || (!sawSection && moment.downbeat) || next.isHarder(than: current) {
            tier = next
        }
        return tier ?? current
    }

    /// Music that isn't hard in a track's first `settleSeconds`, while the music as shown is
    /// still easing from the last track's: an eased view change at a section's start, drawn
    /// from the hard tier's stream, as music that isn't hard always got. Holding still instead
    /// would skip those draws and change a hard track's later sequences.
    mutating func stepSettling(_ moment: Moment, blocked: Bool, rate: Float, dt: Float) {
        if moment.sectionStart, !blocked, tween == nil, random.next() < rate {
            startGentleTween(moment)
        } else if tween == nil {
            let share = SongCues.share(dt, Self.cuttingSeconds)
            cutDistance += (1 - cutDistance) * share
            frame.elevation -= frame.elevation * share
        }
    }

    /// Medium music: at a section's start, a jump to a view of the shape showing on the
    /// section's first beat (`due`), or with none an eased view change; on another phrase's
    /// downbeat a rotation, or where the riff leads (`lock`), on a beat after each change of
    /// its figure the riff's (ADR 0365). While a new look assembles, no section's or phrase's
    /// move starts, and the camera drifts on as it was (ADR 0553). Calm music's path runs after the tweens
    /// (`followPath`).
    mutating func stepSofter(
        _ tier: CameraTier, moment: Moment, blocked: Bool, cadence: Bool, due: Bool, rate: Float,
        dt: Float
    ) {
        let views = moment.formation.shotViews
        if tier != .medium || blocked || views.isEmpty { sectionJump = false }
        guard tier == .medium else { return }
        // The medium tier draws from its own stream (`softRandom`).
        swap(&random, &softRandom)
        defer { swap(&random, &softRandom) }
        let riffLed = lock(moment) == .riff
        if moment.sectionStart, !blocked, !views.isEmpty || tween == nil, random.next() < rate {
            if moment.assembling { return }
            // In an opening an eased move takes the place of the jump (ADR 0428).
            if moment.opening != nil {
                openingMove(moment)
            } else if views.isEmpty {
                startGentleTween(moment)
            } else {
                sectionJump = true
            }
        } else if riffLed, due, riffChanged, !moment.sectionStart, !cadence,
            random.next() < rate
        {
            turnWithTheRiff(
                views, moment: moment, stride: CameraPattern.Count.stride(moment.beatSeconds))
        } else if !riffLed, moment.downbeat, !moment.sectionStart, !cadence,
            random.next() < rate
        {
            if moment.assembling { return }
            startRotation(
                views, moment: moment, beats: ShotMove.row(.rotation).beats, paced: true)
        } else if tween == nil, views.isEmpty {
            // Where the course chose to stand, it stands.
            let share = SongCues.share(dt, Self.cuttingSeconds) * (1 - min(course.share, 1))
            cutDistance += (1 - cutDistance) * share
            frame.elevation -= frame.elevation * share
        }
        if sectionJump, due {
            sectionJump = false
            cut(to: views, moment: moment, jumpCut: false, turning: 0)
        }
    }

    /// A rotation (`ShotMove.Kind.rotation`) or an arrival: an eased turn over `beats` that
    /// arrives on a beat, to a view of the shape showing, or with none a turn of the gentle
    /// tween's size; `paced`, at least Camera Pace's seconds (`CameraPace`). It, or a move that
    /// may be cut to `shortest` seconds, keeps out of a drop's preparation (`startTween`).
    mutating func startRotation(
        _ views: [ShapeView], moment: Moment, beats: Float, paced: Bool = false,
        shortest: Float? = nil
    ) {
        let timed = beats * timing.beatSeconds
        let seconds = paced ? CameraPace.lengthened(timed, pace: moment.pace) : timed
        let least = Self.tweenSeconds.lowerBound
        if !paced, shortest == nil, course.share > 0, isFinishing(within: timed) { return }
        if views.isEmpty {
            let turn = (0.35 + 0.5 * random.next()) * .pi * (random.next() < 0.5 ? 1 : -1)
            let old = CameraCourse.Move(
                turn: turn,
                elevation: Self.leaned(random.next() * 2 - 1, to: registerLean)
                    * Self.gentleElevation, distance: gentleDistance(random.next()))
            guard
                let move = roamed(
                    or: old, calm: moment.calm, mayStay: paced,
                    over: paced ? CameraPace.most : seconds)
            else { return }
            startTween(
                turn: move.turn, toElevation: move.elevation, toDistance: move.distance,
                seconds: paced
                    ? unhurried(seconds, turn: move.turn, to: move.elevation) : seconds,
                least: paced ? least : unwhipped(least, turn: move.turn, to: move.elevation),
                paced: paced, shortest: shortest)
            return
        }
        if paced, course.takes(), course.stays(good: goodView) { return }
        let drawn = drawShot(
            views, moment: moment, jumpCut: false, turning: 0,
            eased: paced ? CameraPace.most : seconds)
        let (turn, elevation) = turned(to: drawn, moment: moment)
        let started = startTween(
            turn: turn, toElevation: elevation, toDistance: drawn.distance,
            seconds: paced ? unhurried(seconds, turn: turn, to: elevation) : seconds,
            least: paced ? least : unwhipped(least, turn: turn, to: elevation),
            paced: paced, shortest: shortest)
        if started { shot = drawn }
    }

    /// Calm music's path: started from the frame shown and the speed it moves at, then
    /// followed; outside calm the roll eases back to level.
    mutating func followPath(_ tier: CameraTier, moment: Moment, dt: Float) {
        guard tier == .calm else {
            frame.roll -= frame.roll * SongCues.share(dt, Self.cuttingSeconds)
            return
        }
        let drawing = CalmPath.Drawing(
            calm: moment.calm, turnCeiling: moment.turnCeiling, rollCeiling: moment.rollCeiling,
            whole: moment.formation.shapeKind.organicWhole, lean: registerLean,
            leanings: course.leanings, roams: min(course.share, 1))
        if path == nil {
            let speeds = tween?.velocity ?? .zero
            paths += 1
            path = CalmPath(
                seed: seed ^ paths &* 0x2C1B_3C6D,
                from: CalmPath.Point(frame.angle, frame.elevation, cutDistance, frame.roll),
                velocity: CalmPath.Point(speeds.x, speeds.y, speeds.z, 0), drawing: drawing)
            tween = nil
        }
        guard var running = path else { return }
        let (point, velocity) = running.step(dt: dt, drawing)
        path = running
        pathVelocity = velocity
        frame.angle = Self.wrapAngle(point.x)
        (frame.elevation, cutDistance, frame.roll) = (point.y, point.z, point.w)
    }

    /// Ends the calm path, if it runs, on an eased move that starts at the path's speed and
    /// comes to rest over `pathSettleSeconds` (rule 4).
    mutating func leavePath() {
        guard path != nil else { return }
        path = nil
        let seconds = Self.pathSettleSeconds
        let v = pathVelocity
        startTween(
            turn: 0.5 * v.x * seconds, toElevation: frame.elevation + 0.5 * v.y * seconds,
            toDistance: cutDistance + 0.5 * v.z * seconds, seconds: seconds, least: seconds,
            speeds: SIMD3(v.x, v.y, v.z))
    }
}

extension ShotMove {
    /// The move's length in beats, 0 for one measured in seconds.
    var beats: Float {
        if case .beats(let beats) = length { return beats }
        return 0
    }
}
