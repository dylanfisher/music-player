import Foundation
import simd

/// The camera's rhythmic jump sequences, eased view tweens and pushes (ADR 0250, ADR 0256),
/// beside the drift. Hard music runs beat-locked jump sequences across 16-, 32-, or 64-beat
/// stretches (either a small step on beats 1–3 with an opposite-side jump on beat 4, or clean
/// jumps every 4 beats). View changes outside a rhythmic sequence—section changes, non-hard
/// music, and returning to baseline—ease smoothly over 0.35–0.75 s without clearing trails;
/// on a calm track a section change eases over up to ten times as long and turns less.
/// A jump never lands with a burst or comet, within `afterBurstBeats` of a burst, or while
/// the flock gathers for a planned event, but for a drop's own (`jumpFar`); while a look's
/// showing is younger than it needs to count, a sequence ends and one due to start waits for
/// it. A sequence starts only on the
/// clock's bar line, so a section that starts off the bar starts its sequence on the next one.
/// After a sequence the camera rests for the cuts it made before it draws another, longer as
/// the track has cut more, so a track whose sequences cut on every beat rests longer than one
/// whose cut every bar, and one that has cut little rests less.
/// While a shape shows, a jump lands on a shot of its views (`CameraShot`, 99v2b), and inside
/// a sequence it fires in the frame that contains the beat the clock expects; a view change
/// eases on a minimum-jerk curve that carries the speed of the one it cuts in on, arrives on
/// a beat and turns no faster than the comfort ceiling over a bar.
/// Values in, values out; seeded by the track.
package struct CameraCuts {
    /// What the renderer takes each frame: added to the orbit's azimuth and elevation (radians),
    /// what the camera's distance is multiplied by, whether an instant rhythmic jump fired
    /// this frame (after which trails start over), and the roll about the line of sight
    /// (radians, the calm path's, ADR 0317), and what the floored distance is multiplied by
    /// across a build (ADR 0318).
    package struct Frame: Equatable {
        package var angle: Float
        package var elevation: Float
        package var distance: Float
        package var cut: Bool
        var roll: Float = 0
        var push: Float = 1
        /// How far in the look round from inside is, 0 to 1, and its turn about the center
        /// (`CameraExplore`).
        var explore: Float = 0
        var exploreTurn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        /// What it looks at besides the flock's middle (`CameraSubject`).
        var subject = CameraSubject.Frame()
        /// How far it stands close on a hard edge, 0 to 1, where the floor lets it (`stepClose`).
        var close: Float = 0
        /// The turn the rare moves have given the view (`CameraRare`), and what is laid over it.
        var rare = CameraRare.Frame()
        var laid = CameraLaid.Frame()

        package init(angle: Float = 0, elevation: Float = 0, distance: Float = 1, cut: Bool = false)
        {
            self.angle = angle
            self.elevation = elevation
            self.distance = distance
            self.cut = cut
        }
    }

    /// What the director tells it about this frame.
    package struct Moment {
        /// A beat began this frame.
        var beatBegan = false
        /// A beat began this frame and the clock's count of beats is a multiple of 4.
        var barLine = false
        /// A phrase's downbeat began this frame, and whether a section of the map starts there.
        var downbeat = false
        var sectionStart = false
        /// A burst or a comet fired this frame, beats since the last burst, and how far the
        /// flock is prepared for a planned event.
        package var burst = false
        var beatsSinceBurst = Float.infinity
        var preparation: Float = 0
        /// A look's showing is younger than it needs to count (99u's Time on shape).
        var holding = false
        /// The track's hardness and calm, as shown.
        package var hardness: Float = 0
        package var calm: Float = 0
        /// The shown formation and its axis, whose views a jump lands on (rule 16).
        var formation = Formation.director
        var axis = SIMD3<Float>(0, 1, 0)
        /// Whether the beat the clock expects falls in this frame, and whether it starts a
        /// bar (`ShotMove.fires`); nil while the clock expects none, when the beat heard is
        /// the one.
        var beatDue: Bool?
        var barDue: Bool?
        /// The seconds to the beat the clock expects, and a beat's length, for a move that
        /// arrives on a beat; nil while it expects none.
        var timeToBeat: Float?
        var beatSeconds: Float = 0.5
        /// The comfort ceiling on the camera's turn over a bar, in radians a second (a
        /// directed value, `Tune.cameraTurnCeiling`), and on the calm path's roll
        /// (`Tune.cameraRollCeiling`).
        var turnCeiling = Float.infinity
        var rollCeiling: Float = 0
        /// The least an ordinary eased move lasts, in seconds (a directed value,
        /// `Tune.cameraPace`, `CameraPace`); 0 leaves each its own length.
        var pace: Float = 0
        /// The seconds to where the preparation for the next planned drop starts, 0 in it, by
        /// which a paced move ends (`CameraPace.fitted`); nil with no drop next.
        var toPreparation: Float?
        /// The clock's count of beats begun, and its phrase's length in beats, which a
        /// pattern's form is laid over (`CameraPattern.Count`).
        var beats = 0
        var phraseBeats = 16
        /// The camera's plan where the track has a map (99v2e): the pattern a sequence takes,
        /// the sizes it lands on, a fill or a hold; nil draws live. And how far a fade pulls
        /// the camera out to far, 0 to 1.
        var planned: CameraPlan.Pick?
        var pull: Float = 0
        /// The sizes a cut lands on with no plan (`CameraShot.evenSizes` under Praised
        /// Leanings off).
        var sizes = CameraShot.cutSizes
        /// The leads a sequence may lock to besides the kick, and the planned drop a build
        /// counts back from (ADR 0365).
        var leads = Leads()
        /// Whether a new look is assembling out of the old one (`SlowChange`): no section or phrase
        /// starts an eased turn or a jump to a view meanwhile (ADR 0553).
        var assembling = false
        /// Whether a rare move may start, or an arc, and be one through the look; seconds to a build.
        var travels = false, swings = false
        var passes = false
        var toBuild: Float?
        /// The seconds left of the track's opening, before its map's first planned drop
        /// (`OpeningMoves`); nil out of one.
        var opening: Float?
        /// How far a dense break has built, a bar of the break's row (`BreakPace`); nil with none.
        var breakStep: Int?
        /// Whether the flock gathers for the densest break's top, which the break's moves lead to.
        var nearBreakTop = false
        /// Whether the look shown has a hard edge (`CameraStay.hasEdge`); nil while it is new
        /// or mingling and can't change yet.
        var edge: Bool? = false
        /// How far the push between cuts and the lens's wander let go, 0 to 1: a hard track's
        /// quiet stretch (`ShapeOrganic.hardHold`) times the look's formed share and Form Clarity.
        var hold: Float = 0
    }

    /// The rhythmic beat pattern for a hard-music jump sequence.
    enum Pattern: String, Equatable {
        /// Small consistent step/nudge on beats 1–3 and an opposite-side jump on beat 4.
        case nudgeAndFlip
        /// Clean jump on beat 1 of every 4-beat bar.
        case everyFourBeats
        /// A jump on beat 1 and an arrival from beat 3 that lands on the next bar's jump.
        case jumpEase
        /// Jumps on the bar that rotations creep into over the phrase until they replace them.
        case creep
        /// A jump on the bar, and in the phrase's second half a stutter zoom and its snap back.
        case stutterSnap
        /// A jump on the bar, and on each beat of the phrase's last bar.
        case fill
        /// Jumps on the sure bar's second and fourth beats.
        case backbeat
        /// An arrival on each change of the riff's figure.
        case riff
        /// Jumps whose gaps halve toward the planned drop, then a hold.
        case build
        /// Moves closer together the further a dense break builds.
        case breaks = "break"
    }

    /// An active beat-locked jump sequence.
    struct Sequence: Equatable {
        var pattern: Pattern
        var totalBeats: Int
        var beatIndex: Int = 0
        var sign: Float
        var nudgeAngle: Float
        var nudgeElevation: Float
        /// Where its beats fall in the phrase, and the clock's beats it has counted.
        var count = CameraPattern.Count()
        var clockBeats = 0
    }

    struct Tween: Equatable {
        var fromAngle: Float
        var deltaAngle: Float
        var fromElevation: Float
        var toElevation: Float
        var fromDistance: Float
        var toDistance: Float
        var elapsed: Float = 0
        var duration: Float
        /// The angle's, the elevation's and the distance's speeds a second it starts at, which
        /// the move it cut in on left (rule 4).
        var speeds = SIMD3<Float>.zero

        /// The speeds a second it has `elapsed` into it.
        var velocity: SIMD3<Float> {
            let s = elapsed / max(duration, 1e-4)
            let deltas = SIMD3(deltaAngle, toElevation - fromElevation, toDistance - fromDistance)
            return SIMD3(
                ShotMove.minimumJerkSlope(deltas.x, at: s, speed: speeds.x * duration),
                ShotMove.minimumJerkSlope(deltas.y, at: s, speed: speeds.y * duration),
                ShotMove.minimumJerkSlope(deltas.z, at: s, speed: speeds.z * duration)) / duration
        }
    }

    /// A jump lands no sooner than this many beats after a burst.
    static let afterBurstBeats: Float = 8
    /// The preparation over which the flock is gathering for a planned event.
    static let preparing: Float = 0.05
    /// How far a push closes in, as a share of the distance, over `pushSeconds`; music that
    /// doesn't cut swings in and out by `calmPush` over `calmPushSeconds`.
    package static let push: Float = 0.25
    static let pushSeconds: Float = 30
    static let calmPush: Float = 0.12
    static let calmPushSeconds: Float = 90
    /// How far the camera closes in across a build, as a share of the distance, at its full
    /// preparation (ADR 0318).
    static let buildPush: Float = 0.2
    /// How much more of the distance the push closes over a build's last `quickenBeats`, at its
    /// full preparation, rising as their square so it quickens into the drop; none on calm
    /// music.
    static let quickenPush: Float = 0.1
    static let quickenBeats: Float = 8
    /// The share of the distance a build's jump cuts in to (ADR 0365).
    static let buildIn: Float = 0.8
    /// The distances a jump picks between, as shares of the directed distance.
    static let distances: ClosedRange<Float> = 0.7...1.3
    /// Rhythmic sequence lengths in beats.
    static let sequenceLengths = [16, 32, 64]
    /// The beats of rest after a sequence, for each cut it made, at `aimedCuts` a minute; the
    /// rest scales with the track's cuts a minute, measured over `densitySeconds`.
    static let restPerCut: Float = 1
    static let aimedCuts: Float = 20
    static let densitySeconds: Float = 120
    /// Duration range for fast eased camera tweens, in seconds.
    static let tweenSeconds: ClosedRange<Float> = 0.35...0.75
    /// At full calm a section change's tween lasts this many times as long and turns this
    /// share of the way, so a calm track's camera never whips (about 0.5 rad/s at most).
    static let calmTweenStretch: Float = 10
    static let calmTurn: Float = 0.4
    /// Elevation reach for hard rhythmic jumps and for gentle eased tweens, in radians.
    static let maxElevation: Float = 0.75 * .pi
    static let gentleElevation: Float = 0.45
    /// Per-beat step range for `.nudgeAndFlip` on beats 1–3.
    static let nudgeAngleRange: ClosedRange<Float> = 0.14...0.26
    static let nudgeElevationRange: ClosedRange<Float> = 0.06...0.14
    /// The least turn of a shot's flip on a nudge-and-flip's fourth beat, to the shape's other
    /// side, where a view lets it.
    static let flipTurn: Float = 1
    /// The share of the rig's turn ceiling (`CameraRig.turnCeiling`) an eased move's fastest
    /// point stays under, so the rig never holds a move back.
    static let rigShare: Float = 0.9

    package internal(set) var frame = Frame()
    /// The active rhythmic jump sequence, if one is running.
    var activeSequence: Sequence?
    var tween: Tween?
    /// Whether an eased view change runs, for a corpus run's survey (`DirectorTrace`).
    var isTweening: Bool { tween != nil }
    var random: SeededRandom
    /// The distance the last jump or tween set, which the push moves from.
    var cutDistance: Float = 1
    var sinceCut: Float = 0
    private var seconds: Float = 0
    /// How far the camera follows the cuts' push rather than the slow swing, eased over
    /// `cuttingSeconds` as the character changes.
    private var cutting: Float = 0
    /// A downbeat drew a sequence off the bar or while a showing held, and it starts on the
    /// first bar line that nothing blocks.
    private var waiting = false
    /// The running sequence's cuts so far, and the beats left of the rest after the last one.
    private var sequenceCuts = 0
    private var restBeats = 0
    /// The track's cuts a second, eased over `densitySeconds`.
    private var density: Float = 0
    static let cuttingSeconds: Float = 10
    /// The moment's `hold`, eased over `stillSeconds` each way, so the camera's one move out
    /// is slow and the drop that ends the quiet stretch is answered by none (ADR 0513).
    private(set) var still: Float = 0
    static let stillSeconds: Float = 8
    /// The size of the last shot a jump landed on, and its view's distance.
    var shot = CameraShot(offAxis: .pi / 2, around: 0)
    /// The beat the clock expects fired a sequence's jump a frame early, so the beat heard
    /// next doesn't fire it again.
    private var firedEarly = false
    /// The last moment's clock and ceiling, for a return tween started between steps.
    var timing = Moment()
    /// How high the melody's register is over the next bars, -1 to 1, which the next eased
    /// move's height leans to by `registerShare` (`LeadRegister.camera`); 0 for no lean.
    var registerLean: Float = 0
    static let registerShare: Float = 0.4
    /// The view that suits the instrument that came in, 1 close to -1 far, which the next eased
    /// move's distance leans to (`EntranceAnswer.view`): by `viewShare` where it is drawn from a
    /// range, and on a shape's views by up to `viewSizes` more draws of the nearest or the
    /// furthest size it may take. 0 for no lean.
    var viewLean: Float = 0
    static let viewShare: Float = 0.5
    static let viewSizes: Float = 2
    /// The tier the camera moves in (ADR 0317), nil until a track's first step; the seconds
    /// since the track started; whether a section of the map has started on it.
    var tier: CameraTier?
    var tierSeconds: Float = 0
    var sawSection = false
    /// The calm tier's path while it runs, its velocity a second, the paths drawn on the
    /// track, and how far the distance follows the path rather than the push and the swing,
    /// eased over `cuttingSeconds`.
    var path: CalmPath?
    var pathVelocity = CalmPath.Point.zero
    var paths: UInt32 = 0
    var pathing: Float = 0
    /// Medium music's section drew a jump, which fires on the section's first beat.
    var sectionJump = false
    /// Whether the build pushes the camera in (ADR 0318); off only for a still that shows the
    /// push by its absence.
    var pushesOnBuilds = true
    /// The push's quickening toward a drop, 0 to 1, eased over a beat as the preparation is.
    var quickening: Float = 0
    var pushing: Glide?
    /// A drop this step jumps the camera out to far (`DropMoves.opensFar`), and whether it still
    /// stands there.
    var dropJumps = false
    private var standsFar = false
    /// The track's seed, which the calm path's legs are drawn from.
    var seed: UInt32
    /// The look round from inside, stepped by the director before the cuts.
    var explore: CameraExplore
    /// What the camera looks at, stepped by the director once the frame's shape is known.
    var subject: CameraSubject
    /// Where it goes next, which the director says how far to follow.
    var course: CameraCourse
    /// Its rare moves, the kind that started this step, and what it remembers of a section.
    var rare: CameraRare
    var rareStarted: CameraRare.Kind?
    var memory = CameraMemory()
    /// Whether the last look that had settled has a hard edge, and how far the look is a figure read
    /// whole, eased.
    var hasEdge = false, wholeness: Float = 0
    /// The medium tier's draws, apart from the hard tier's so a track that reads medium for a
    /// while doesn't change the sequences it draws once it reads hard.
    var softRandom: SeededRandom
    /// The stutter zoom under way, until its snap back or the sequence's end.
    var stutter: CameraStutter?
    /// The seconds to a build's jump on the 8th after its beat, while one is due, and the
    /// distance the build started from.
    var eighth: Float?
    var buildDistance: Float = 1
    /// The riff's figure changed since the last beat, so the riff's row moves on the next.
    var riffChanged = false
    /// The pattern of a sequence that started this step, and whether the riff's row turned,
    /// for the log.
    var started: Pattern?
    var riffTurned = false
    /// The log's words for a sequence started, before its pattern, and for the riff's turn.
    package static let startedNote = "camera pattern "
    package static let riffNote = "camera riff turn"
    /// Rows a lead or the drop would take that are left out; only for a still that shows a
    /// row by its absence.
    var offRows: Set<Pattern> = []
    /// The opening's eased moves, the stay after a run of cuts (ADR 0428), a loop's own cuts and a
    /// run of hits', and what they lay over the camera's way.
    var openingMoves: OpeningMoves
    var stay = CameraStay(), loop = LoopCuts()
    var micro = MicroCuts(seed: 0), arcs = CameraArcs(seed: 0), laid = CameraLaid()

    init(seed: UInt32) {
        self.seed = seed
        random = Self.random(seed)
        softRandom = SeededRandom(seed: seed ^ 0x50F7_C0DE)
        openingMoves = OpeningMoves(seed: seed)
        explore = CameraExplore(seed: seed)
        subject = CameraSubject(seed: seed)
        course = CameraCourse(seed: seed)
        rare = CameraRare(seed: seed)
    }

    private static func random(_ seed: UInt32) -> SeededRandom {
        SeededRandom(seed: seed ^ 0x5A17_C0DE)
    }

    /// A new track's seed: the cuts' randomness starts over, and a running sequence ends and
    /// eases back, so the camera doesn't hold the old track's view or jump in one frame.
    mutating func reseed(_ seed: UInt32) {
        self.seed = seed
        random = Self.random(seed)
        softRandom = SeededRandom(seed: seed ^ 0x50F7_C0DE)
        openingMoves = OpeningMoves(seed: seed)
        explore = CameraExplore(seed: seed)
        subject = CameraSubject(seed: seed)
        course = CameraCourse(seed: seed)
        rare.reseed(seed)
        memory = CameraMemory()
        (tier, tierSeconds, sawSection, paths, sectionJump) = (nil, 0, false, 0, false)
        (waiting, standsFar) = (false, false)
        sought()
        (stay, loop) = (CameraStay(), LoopCuts())
        (restBeats, density) = (0, 0)
        shot = CameraShot(offAxis: .pi / 2, around: 0)
    }

    /// Ends a running sequence, easing back to the front view: on a new track, and on a seek,
    /// after which the sequence's beats would land off the bar.
    mutating func endSequence() {
        guard activeSequence != nil else { return }
        finishSequence()
    }

    /// A new track or a seek: the drop the last step led to is no longer ahead, so the ease back
    /// isn't held to it.
    mutating func sought() {
        timing.toPreparation = nil
        loop.leave()
        endSequence()
    }

    /// Ends the running sequence, easing back, and starts the rest its cuts earned, and after
    /// a run of cuts a stay (`CameraStay`).
    /// A build's sequence ends on its drop without the ease back: its last shot holds into
    /// the drop, whose move frames the flock.
    mutating func finishSequence(returning: Bool = true) {
        activeSequence = nil
        stutter = nil
        eighth = nil
        let dense = 60 * density / Self.aimedCuts
        restBeats = Int((Float(sequenceCuts) * Self.restPerCut * dense).rounded())
        sequenceCuts = 0
        stay.begin()
        if returning { startReturnTween() }
    }

    /// Whether music this hard and calm runs rhythmic jump sequences at all.
    static func cuts(hardness: Float, calm: Float) -> Bool {
        calm < LookDirector.calmLooks
            && TrackCharacter.smooth(hardness, LookDirector.hardCuts) >= 0.5
    }

    /// Wraps an angle in radians into `(-π, π]`.
    static func wrapAngle(_ angle: Float) -> Float {
        var wrapped = angle.truncatingRemainder(dividingBy: 2 * .pi)
        if wrapped > .pi { wrapped -= 2 * .pi }
        if wrapped <= -.pi { wrapped += 2 * .pi }
        return wrapped
    }

    /// The frame for a step of `dt` at `moment`, cutting or tweening by `rate`, 0 for off.
    package mutating func step(dt: Float, moment: Moment, rate: Float) -> Frame {
        (seconds, course.since) = (seconds + dt, course.since + dt)
        (started, riffTurned, memory.brought) = (nil, false, nil)
        if moment.leads.riffChanged { riffChanged = true }
        let jumping = dropJumps
        dropJumps = false
        // While the plan holds, the push between cuts lets go as it came in: the camera stands
        // back at its shot.
        sinceCut =
            moment.planned.map { $0.pattern == nil } == true ? max(sinceCut - dt, 0) : sinceCut + dt
        still += (moment.hold - still) * SongCues.share(dt, Self.stillSeconds)
        // Held still, the push goes back too, so letting go starts it over.
        if still > 0 { sinceCut = max(sinceCut - 2 * dt * still, 0) }
        frame.cut = false
        guard rate > 0 else {
            frame = Frame()
            cutDistance = 1
            (activeSequence, tween, stutter, eighth) = (nil, nil, nil, nil)
            (waiting, sequenceCuts, restBeats) = (false, 0, 0)
            (path, pathing, quickening, standsFar) = (nil, 0, 0, false)
            loop.leave()
            (stay, laid, arcs) = (CameraStay(), CameraLaid(), CameraArcs(seed: 0))
            return frame
        }
        let tier = decideTier(moment, dt: dt)
        let isHard = tier == .hard
        openingMoves.step(dt: dt, moving: tween != nil)
        stay.step(dt: dt, barSeconds: Self.barSeconds(moment), edge: moment.edge)
        // In an opening a sequence is drawn at a share of the rate (ADR 0428).
        let opened = moment.opening != nil ? OpeningMoves.cutShare * rate : rate
        let drawn = opened * loop.leaves
        // For a track's first seconds the softer tiers do what music that isn't hard always
        // did (`settleSeconds`), and so does calm music while no shape with views shows: the
        // path turns about a shape's views, and on the flock's own looks its turn evened out
        // the haze's banks.
        let settling = tierSeconds < Self.settleSeconds
        let old = settling || (tier == .calm && moment.formation.shotViews.isEmpty)
        let soft: CameraTier = old && tier == .calm ? .medium : tier
        pathing += ((soft == .calm ? 1 : 0) - pathing) * SongCues.share(dt, Self.cuttingSeconds)
        cutting += ((isHard ? 1 : 0) - cutting) * SongCues.share(dt, Self.cuttingSeconds)
        // The build's sequence is the one exception to rule 8's hold while the flock gathers
        // for a planned event: it counts back to that drop.
        let building = isHard && moment.leads.toDrop != nil && !offRows.contains(.build)
        let breaking = isHard && !building && followsBreak(moment)
        if !breaking, activeSequence?.pattern == .breaks { finishSequence(returning: !building) }
        // A build ends a stay as it is the exception to rule 8's hold: it counts back to a
        // planned drop (ADR 0428). So does a dense break that builds.
        if building || breaking { stay.end() }
        // A stay after a run of cuts (ADR 0428) is waited out as rule 8's moments are.
        let held =
            moment.burst || moment.beatsSinceBurst < Self.afterBurstBeats
            || (moment.preparation >= Self.preparing && !building
                && !(breaking && moment.nearBreakTop))
            || stay.isOn
        memory.enter(course.share > 0 ? moment.planned?.visit : nil)
        stepRare(moment, free: !held && !moment.holding && !waiting && !building && !breaking)
        // Nothing else moves while a rare move does, nor but for a loop's cuts while arcs do.
        let taken = held || rare.holds
        let cadence = held || rare.holds || arcs.isOn
        let blocked = cadence || moment.holding
        if !building, activeSequence?.pattern == .build { finishSequence(returning: false) }

        timing = moment
        let late = moment.beatBegan && !firedEarly
        let due = moment.beatDue.map { $0 || late } ?? moment.beatBegan
        let barDue = moment.barDue.map { $0 || (late && moment.barLine) } ?? moment.barLine
        if moment.beatBegan { firedEarly = false }
        if moment.beatDue == true { firedEarly = true }
        // The clock's count of the beat that fires, and whether it starts a bar of the
        // pattern's beats, folded on a clock that counts fast.
        let firing = moment.beatDue == true ? moment.beats + 1 : moment.beats
        let stride = CameraPattern.Count.stride(moment.beatSeconds)
        let foldedBar = stride == 1 || firing % (Director.barBeats * stride) == 0
        if let distance = stutter?.step(dt: dt) { cutDistance = distance }
        stepEighth(dt: dt)

        if blocked || !isHard { endSequence() }
        if !isHard || cadence { waiting = false }
        if moment.beatBegan, restBeats > 0 { restBeats -= 1 }
        let rested = restBeats == 0
        if soft != .calm { leavePath() }
        let looping = stepLoop(
            moment, due: due, free: !building && !breaking && !settling, blocked: taken,
            idle: activeSequence == nil && !waiting, drawn: opened)
        if looping {
            // The loop's cuts have the camera.
        } else if !isHard, old {
            stepSettling(moment, blocked: blocked, rate: rate, dt: dt)
        } else if !isHard {
            stepSofter(
                tier, moment: moment, blocked: blocked, cadence: cadence, due: due, rate: rate,
                dt: dt)
        } else if moment.holding {
            if moment.downbeat, !cadence, !waiting, rested,
                random.next() < (moment.sectionStart ? drawn : 0.5 * drawn)
            {
                waiting = true
            }
        } else if building, !blocked {
            stepBuild(moment, due: due)
        } else if breaking, !blocked {
            waiting = false
            stepBreak(moment, due: due, firing: firing)
        } else if !blocked {
            if waiting {
                if barDue, foldedBar {
                    waiting = false
                    startSequence(moment, beat: firing)
                }
            } else if var sequence = activeSequence {
                if due {
                    sequence.clockBeats += 1
                }
                if due, sequence.clockBeats % sequence.count.stride == 0 {
                    sequence.beatIndex += 1
                    if sequence.beatIndex >= sequence.totalBeats {
                        finishSequence()
                    } else {
                        applySequenceBeat(sequence, moment: moment)
                        activeSequence = sequence
                    }
                } else if due {
                    activeSequence = sequence
                }
            } else if moment.downbeat,
                rested, random.next() < (moment.sectionStart ? drawn : 0.5 * drawn)
            {
                if moment.barLine, foldedBar {
                    startSequence(moment, beat: firing)
                } else {
                    waiting = true
                }
            } else if opensMove(moment, waiting: waiting) {
                // In an opening an eased move takes the place of a cut or of the section's
                // quick tween.
                openingMove(moment)
            } else if moment.downbeat, moment.sectionStart, moment.opening == nil,
                !moment.assembling
            {
                startGentleTween(moment)
            }
        }
        if jumping { jumpFar(moment) }
        if standsFar, !blocked { returnFromFar() }
        let free = !taken && !building && !breaking && !settling && !waiting && !standsFar
        stepLaid(moment, dt: dt, rate: opened, free: free, barDue: barDue)

        if due { riffChanged = false }
        if frame.cut {
            sequenceCuts += looping ? 0 : 1
            stay.cut()
        }
        density += ((frame.cut ? 1 : 0) - density * dt) / Self.densitySeconds
        advanceTween(dt: dt)
        turnRare(moment, dt: dt)
        followPath(soft, moment: moment, dt: dt)

        // Between cuts the camera closes in, eased out over the push; music that doesn't cut
        // swings slowly in and out instead, and calm music's path sets the distance itself.
        let x = min(sinceCut / Self.pushSeconds, 1)
        let pushed = 1 - Self.push * x * (2 - x)
        let swing = 1 - Self.calmPush * (0.5 - 0.5 * cos(2 * .pi * seconds / Self.calmPushSeconds))
        var factor = swing + (pushed - swing) * cutting
        if still > 0 { factor += (1 - factor) * still }
        frame.distance =
            cutDistance * (factor + (1 - factor) * pathing)
            * (1 + (CameraShot.Size.far.distance - 1) * moment.pull)
        stepClose(edge: moment.edge, dt: dt)
        let push = builtPush(moment, dt: dt)
        frame.push = pushesOnBuilds ? push : 1
        return frame
    }

    /// A drop's jump: out to far along the line of sight, on the drop's frame, so the space
    /// opens where the build closed in. The one jump that lands with a burst: the drop's move
    /// is a cut itself, so they are one event. A figure read whole keeps its one distance.
    private mutating func jumpFar(_ moment: Moment) {
        guard !moment.formation.shapeKind.organicWhole else { return }
        frame.cut = true
        sinceCut = 0
        // A calm breakdown's path still running starts again from far.
        (tween, path) = (nil, nil)
        cutDistance = CameraShot.Size.far.distance
        shot.size = .far
        standsFar = true
    }

    /// Once rule 8's hold after the drop is over, the camera glides back from far, unless a
    /// sequence, a turn or the calm path has taken it.
    private mutating func returnFromFar() {
        standsFar = false
        if activeSequence == nil, tween == nil, path == nil { startReturnTween(mayStay: false) }
    }

    /// The build's sequence (ADR 0365), counted back from the planned drop: started at once,
    /// with no draw and no ease back from the sequence it ends, on the first step the build is
    /// heard; on each of the pattern's beats, the row's step that many beats before the drop.
    /// Its jumps cut along the line of sight, in to `buildIn` of the distance it started from
    /// and back out by turns, the last before the hold out: the angle and elevation stay, so
    /// the camera's up that the build's rise climbs along (ADR 0325) stays too. It holds while
    /// the music rests.
    private mutating func stepBuild(_ moment: Moment, due: Bool) {
        waiting = false
        if activeSequence?.pattern != .build {
            if activeSequence != nil { finishSequence(returning: false) }
            activeSequence = Sequence(
                pattern: .build, totalBeats: .max, sign: 1, nudgeAngle: 0, nudgeElevation: 0,
                count: CameraPattern.Count(beatSeconds: moment.beatSeconds))
            buildDistance = cutDistance
            started = .build
        }
        if moment.leads.resting { eighth = nil }
        guard due, !moment.leads.resting, let sequence = activeSequence,
            let toDrop = moment.leads.toDrop
        else { return }
        // The beats from the beat that fires to the drop, in the pattern's beats.
        let ahead = moment.beatDue == true ? (moment.timeToBeat ?? 0) / moment.beatSeconds : 0
        let beats = Int((toDrop - ahead).rounded())
        let stride = sequence.count.stride
        guard beats % stride == 0 else { return }
        let row = CameraPattern.row(.build)
        let step = row.step(fromDrop: beats / stride)
        guard [.jump, .eighths].contains(step) else { return }
        // The jumps left to the drop, this one among them, say in or out.
        let closer = row.jumps(through: beats / stride) % 2 == 0
        if moment.opening != nil {
            easeBuild(in: closer, beats: beats / stride, row: row, moment: moment)
            return
        }
        punch(in: closer)
        if step == .eighths {
            eighth =
                (moment.beatDue == true ? moment.timeToBeat ?? 0 : 0)
                + 0.5 * Float(stride) * moment.beatSeconds
        }
    }

    /// A build's jump along the line of sight: in to `buildIn` of the distance the build
    /// started from, or back out to it.
    private mutating func punch(in closer: Bool) {
        frame.cut = true
        sinceCut = 0
        tween = nil
        cutDistance = buildDistance * (closer ? Self.buildIn : 1)
    }

    /// A build's jump on the 8th after its beat, in the frame that contains it: out, after
    /// the beat's in.
    private mutating func stepEighth(dt: Float) {
        guard let left = eighth else { return }
        guard left < dt else {
            eighth = left - dt
            return
        }
        eighth = nil
        punch(in: false)
    }

    /// Starts a sequence on the clock's beat `beat`.
    private mutating func startSequence(_ moment: Moment, beat: Int) {
        var sequence = makeSequence()
        // The plan's pattern in place of the one drawn, which is still drawn so the other
        // draws are the same; a plan that holds starts none.
        if let planned = moment.planned {
            guard let pattern = planned.pattern else { return }
            sequence.pattern = pattern
        }
        // An opening's sequence is the shortest (ADR 0428).
        if moment.opening != nil { sequence.totalBeats = Self.sequenceLengths[0] }
        sequence.count = CameraPattern.Count(
            beat: beat, phraseBeats: moment.phraseBeats, beatSeconds: moment.beatSeconds)
        lock(&sequence, moment: moment)
        started = sequence.pattern
        applySequenceBeat(sequence, moment: moment)
        activeSequence = sequence
        tween = nil
    }

    private mutating func makeSequence() -> Sequence {
        let lengthIndex = min(
            Int(random.next() * Float(Self.sequenceLengths.count)),
            Self.sequenceLengths.count - 1)
        let pattern = CameraPattern.drawn(random.next())
        let sign: Float = random.next() < 0.5 ? 1 : -1
        let nudgeAngle =
            Self.nudgeAngleRange.lowerBound
            + (Self.nudgeAngleRange.upperBound - Self.nudgeAngleRange.lowerBound) * random.next()
        let nudgeElevation =
            Self.nudgeElevationRange.lowerBound
            + (Self.nudgeElevationRange.upperBound - Self.nudgeElevationRange.lowerBound)
            * random.next()
        return Sequence(
            pattern: pattern, totalBeats: Self.sequenceLengths[lengthIndex], beatIndex: 0,
            sign: sign, nudgeAngle: nudgeAngle, nudgeElevation: nudgeElevation)
    }

    /// The step of the sequence's pattern (`CameraPattern`) on its beat.
    private mutating func applySequenceBeat(_ sequence: Sequence, moment: Moment) {
        let row = CameraPattern.row(
            moment.planned?.fills == true ? .fill : sequence.pattern)
        let count = sequence.count
        play(
            row.step(sequence.beatIndex, count: count), row: row, sequence: sequence,
            moment: moment)
    }

    /// Plays `step` of `row` on the sequence's beat.
    mutating func play(
        _ step: CameraPattern.Step, row: CameraPattern, sequence: Sequence, moment: Moment
    ) {
        let count = sequence.count
        let views = moment.formation.shotViews
        // A move of its own ends a stutter left without its snap.
        if ![.rest, .stutter, .snap].contains(step) { stutter = nil }
        switch step {
        case .riff:
            turnWithTheRiff(views, moment: moment, stride: count.stride)
            return
        case .ease:
            let beats = row.beatsToNext(after: sequence.beatIndex, count: count) * count.stride
            startRotation(views, moment: moment, beats: Float(beats))
            return
        case .stutter:
            tween = nil
            stutter = CameraStutter(
                from: cutDistance, lead: moment.beatDue == true ? moment.timeToBeat ?? 0 : 0,
                beatSeconds: Float(count.stride) * moment.beatSeconds)
            return
        case .snap:
            // Back to the distance the stutter started from, in one frame: a cut.
            guard let from = stutter?.from else { return }
            stutter = nil
            frame.cut = true
            sinceCut = 0
            cutDistance = from
            return
        default:
            break
        }
        if !views.isEmpty {
            // A shape shows: the steps land on its views, a nudge is a jump cut from there,
            // which the pattern asks for.
            guard step != .rest else { return }
            cut(
                to: views, moment: moment, jumpCut: step == .nudge,
                turning: step == .flip ? Self.flipTurn : 0)
            return
        }
        switch step {
        case .rest, .ease, .stutter, .snap, .eighths, .riff:
            return
        case .lead, .nudge, .flip:
            frame.cut = true
            sinceCut = 0
            tween = nil
            if step != .flip {
                frame.angle = Self.wrapAngle(frame.angle + sequence.sign * sequence.nudgeAngle)
                frame.elevation = Self.wrapAngle(
                    frame.elevation + sequence.sign * sequence.nudgeElevation)
                cutDistance = max(Self.distances.lowerBound, cutDistance * 0.96)
            } else {
                // Beat 4: jump to the opposite side and shift elevation and distance.
                frame.angle = Self.wrapAngle(frame.angle + .pi)
                frame.elevation = Self.wrapAngle(
                    -frame.elevation + (random.next() * 2 - 1) * 0.35)
                cutDistance =
                    Self.distances.lowerBound
                    + (Self.distances.upperBound - Self.distances.lowerBound) * random.next()
            }
        case .jump:
            jump(moment)
        }
    }

    /// A jump: to a view of the shape showing, or with none to a free turn and elevation.
    mutating func jump(_ moment: Moment) {
        let views = moment.formation.shotViews
        guard views.isEmpty else {
            cut(to: views, moment: moment, jumpCut: false, turning: 0)
            return
        }
        frame.cut = true
        sinceCut = 0
        tween = nil
        func drawn(_ random: inout SeededRandom) -> CameraCourse.Place {
            let turn = (1 + random.next()) / 3 * 2 * .pi
            return CameraCourse.Place(
                angle: frame.angle + (random.next() < 0.5 ? turn : -turn),
                elevation: (random.next() * 2 - 1) * Self.maxElevation,
                distance: BoundOutline.within(Self.distances, random.next()))
        }
        let before = standing
        let place = course.jumped(or: drawn(&random), from: before, drawn)
        (frame.angle, frame.elevation) = (Self.wrapAngle(place.angle), place.elevation)
        cutDistance = place.distance
        landed(from: before)
    }

    /// Jumps to a shot of `views` drawn after the one the camera shows (`drawShot`): its way
    /// into the frame's angles, its size into the distance.
    mutating func cut(
        to views: [ShapeView], moment: Moment, jumpCut: Bool, turning: Float
    ) {
        let before = standing
        let drawn = drawShot(views, moment: moment, jumpCut: jumpCut, turning: turning)
        (frame.angle, frame.elevation) = Self.angles(drawn, axis: moment.axis)
        tween = nil
        frame.cut = true
        sinceCut = 0
        cutDistance = drawn.distance
        shot = drawn
        landed(from: before)
    }

    /// A shot of `views` drawn after the one the camera shows, the frame's angles turned back
    /// into a shot about the axis. A figure read whole keeps its one distance (ADR 0302). An
    /// `eased` move, of that many seconds, leans its sizes to the view that suits an instrument that
    /// came in (`viewLean`).
    mutating func drawShot(
        _ views: [ShapeView], moment: Moment, jumpCut: Bool, turning: Float, eased: Float? = nil
    ) -> CameraShot {
        let sizes = moment.planned?.sizes ?? moment.sizes
        let whole = moment.formation.shapeKind.organicWhole
        let shown = FlockCamera(azimuth: frame.angle, elevation: frame.elevation, distance: 1)
        let from = CameraShot(way: shown.back, axis: moment.axis, size: shot.size)
        (shot.offAxis, shot.around) = (from.offAxis, from.around)
        let read = whole ? views.map { ShapeView(offAxis: $0.offAxis, side: $0.side) } : views
        let taken = whole ? [.full] : eased != nil ? Self.leaned(sizes, to: viewLean) : sizes
        let drawn = CameraShot.next(
            after: shot, views: read, axis: moment.axis, random: &random, jumpCut: jumpCut,
            sizes: taken, turning: turning)
        guard !jumpCut, course.takes() else { return drawn }
        // Where to is the course's; the old draw is still made, so the others keep their order.
        return coursed(
            CameraShot.shots(
                of: read, after: shot, axis: moment.axis, sizes: taken, turning: turning),
            axis: moment.axis, over: eased)
    }

    /// The frame's angle and elevation that look along `shot`'s way back about `axis`.
    static func angles(_ shot: CameraShot, axis: SIMD3<Float>) -> (Float, Float) {
        let way = shot.back(axis: axis)
        return (atan2(way.x, way.z), asin(min(max(way.y, -1), 1)))
    }

    /// A move's drawn height, -1 to 1, leaned by `lean` toward the melody's register, within
    /// the same reach; the drawn one with no lean.
    static func leaned(_ drawn: Float, to lean: Float) -> Float {
        drawn * (1 - registerShare * abs(lean)) + registerShare * lean
    }

    /// `sizes` with the nearest of them, or for a `lean` under 0 the furthest, drawn more often.
    static func leaned(_ sizes: [CameraShot.Size], to lean: Float) -> [CameraShot.Size] {
        let ordered = sizes.sorted { $0.distance < $1.distance }
        guard let suited = lean > 0 ? ordered.first : ordered.last else { return sizes }
        return sizes + Array(repeating: suited, count: Int((viewSizes * abs(lean)).rounded()))
    }

    /// An eased move's distance with no shape's views, `drawn` 0 to 1 across its range, leaned
    /// to `viewLean` within it.
    func gentleDistance(_ drawn: Float) -> Float {
        let suited: Float = viewLean > 0 ? 0 : 1
        return 0.85 + 0.3 * (drawn + Self.viewShare * abs(viewLean) * (suited - drawn))
    }

    mutating func startGentleTween(_ moment: Moment) {
        let calm = moment.calm
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let duration = CameraPace.lengthened(
            (Self.tweenSeconds.lowerBound
                + (Self.tweenSeconds.upperBound - Self.tweenSeconds.lowerBound) * random.next())
                * (1 + (Self.calmTweenStretch - 1) * gate), pace: moment.pace)
        let turn =
            (0.35 + 0.5 * random.next()) * .pi * (random.next() < 0.5 ? 1 : -1)
            * (1 - (1 - Self.calmTurn) * gate)
        let targetElevation =
            Self.leaned(random.next() * 2 - 1, to: registerLean) * Self.gentleElevation
        let targetDistance = gentleDistance(random.next())
        guard
            let move = roamed(
                or: CameraCourse.Move(
                    turn: turn, elevation: targetElevation, distance: targetDistance),
                calm: calm, mayStay: true)
        else { return }
        startTween(
            turn: move.turn, toElevation: move.elevation,
            toDistance: move.distance,
            seconds: unhurried(duration, turn: move.turn, to: move.elevation),
            least: Self.tweenSeconds.lowerBound * (1 + (Self.calmTweenStretch - 1) * gate),
            paced: true)
    }

    /// Eases on from a sequence's or a drop's last view: back to the front one, or where the course
    /// goes next, which may be nowhere where it `mayStay`.
    private mutating func startReturnTween(mayStay: Bool = true) {
        let duration = CameraPace.lengthened(
            (Self.tweenSeconds.lowerBound + Self.tweenSeconds.upperBound) * 0.5,
            pace: timing.pace)
        guard
            let move = roamed(
                or: CameraCourse.Move(turn: 0, elevation: 0, distance: 1),
                calm: timing.calm, mayStay: mayStay)
        else { return }
        startTween(
            turn: move.turn, toElevation: move.elevation,
            toDistance: move.distance,
            seconds: unhurried(duration, turn: move.turn, to: move.elevation),
            least: Self.tweenSeconds.lowerBound, paced: true)
    }

    /// Starts an eased view change from the frame shown, at the speed the running one has
    /// (rule 4), near `seconds` long and no shorter than `least` or than the ceilings let it
    /// turn: its fastest point under the rig's, its busiest bar under the comfort ceiling.
    /// With the clock's beat expected, it arrives on one. A `paced` move (`CameraPace`), or one
    /// that may be cut to `shortest` seconds, ends before the next drop's preparation, or
    /// doesn't start: whether it did.
    @discardableResult
    mutating func startTween(
        turn: Float, toElevation: Float, toDistance: Float, seconds: Float, least: Float,
        speeds: SIMD3<Float>? = nil, paced: Bool = false, shortest: Float? = nil
    ) -> Bool {
        let bar = Float(Director.barBeats) * timing.beatSeconds
        let turning = (turn * turn + pow(toElevation - frame.elevation, 2)).squareRoot()
        let least = max(
            least,
            ShotMove.leastSeconds(
                turn: turning, fastest: Self.rigShare * CameraRig.turnCeiling,
                ceiling: timing.turnCeiling, bar: bar))
        var duration = max(seconds, least)
        if let timeToBeat = timing.timeToBeat {
            duration = ShotMove.arriving(
                duration, least: least, timeToBeat: timeToBeat, beat: timing.beatSeconds)
        }
        if paced || shortest != nil {
            guard
                let fitted = CameraPace.fitted(duration, least: least, shortest: shortest, timing)
            else { return false }
            duration = fitted
        }
        tween = Tween(
            fromAngle: frame.angle, deltaAngle: turn, fromElevation: frame.elevation,
            toElevation: toElevation, fromDistance: cutDistance, toDistance: toDistance,
            duration: duration, speeds: speeds ?? tween?.velocity ?? .zero)
        setsOff(turn: turn, to: toElevation, toDistance, chosen: speeds == nil)
        return true
    }

    private mutating func advanceTween(dt: Float) {
        guard var active = tween else { return }
        active.elapsed = min(active.elapsed + dt, active.duration)
        let s = active.elapsed / max(active.duration, 1e-4)
        let length = active.duration
        func moved(_ delta: Float, _ speed: Float) -> Float {
            ShotMove.moved(delta, along: .minimumJerk, at: s, speed: speed * length)
        }
        frame.angle = Self.wrapAngle(
            active.fromAngle + moved(active.deltaAngle, active.speeds.x))
        frame.elevation =
            active.fromElevation
            + moved(active.toElevation - active.fromElevation, active.speeds.y)
        cutDistance =
            active.fromDistance + moved(active.toDistance - active.fromDistance, active.speeds.z)
        tween = active.elapsed >= active.duration ? nil : active
    }
}
