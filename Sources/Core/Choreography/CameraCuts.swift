import Foundation

/// The camera's rhythmic jump sequences, eased view tweens and pushes (ADR 0250, ADR 0256),
/// beside the drift. Hard music runs beat-locked jump sequences across 16-, 32-, or 64-beat
/// stretches (either a small step on beats 1–3 with an opposite-side jump on beat 4, or clean
/// jumps every 4 beats). View changes outside a rhythmic sequence—section changes, non-hard
/// music, and returning to baseline—ease smoothly over 0.35–0.75 s without clearing trails;
/// on a calm track a section change eases over up to ten times as long and turns less.
/// A jump never lands with a burst or comet, within `afterBurstBeats` of a burst, or while
/// the flock gathers for a planned event; while a look's showing is younger than it needs to
/// count, a sequence ends and one due to start waits for it. A sequence starts only on the
/// clock's bar line, so a section that starts off the bar starts its sequence on the next one.
/// After a sequence the camera rests for the cuts it made before it draws another, longer as
/// the track has cut more, so a track whose sequences cut on every beat rests longer than one
/// whose cut every bar, and one that has cut little rests less.
/// Values in, values out; seeded by the track.
package struct CameraCuts {
    /// What the renderer takes each frame: added to the orbit's azimuth and elevation (radians),
    /// what the camera's distance is multiplied by, and whether an instant rhythmic jump fired
    /// this frame (after which trails start over).
    package struct Frame: Equatable {
        package var angle: Float
        package var elevation: Float
        package var distance: Float
        package var cut: Bool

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
    }

    /// The rhythmic beat pattern for a hard-music jump sequence.
    enum Pattern: Equatable {
        /// Small consistent step/nudge on beats 1–3 and an opposite-side jump on beat 4.
        case nudgeAndFlip
        /// Clean jump on beat 1 of every 4-beat bar.
        case everyFourBeats
    }

    /// An active beat-locked jump sequence.
    struct Sequence: Equatable {
        var pattern: Pattern
        var totalBeats: Int
        var beatIndex: Int = 0
        var sign: Float
        var nudgeAngle: Float
        var nudgeElevation: Float
    }

    private struct Tween: Equatable {
        var fromAngle: Float
        var deltaAngle: Float
        var fromElevation: Float
        var toElevation: Float
        var fromDistance: Float
        var toDistance: Float
        var elapsed: Float = 0
        var duration: Float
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

    package private(set) var frame = Frame()
    /// The active rhythmic jump sequence, if one is running.
    private(set) var activeSequence: Sequence?
    private var tween: Tween?
    /// Whether an eased view change runs, for a corpus run's survey (`DirectorTrace`).
    var isTweening: Bool { tween != nil }
    private var random: SeededRandom
    /// The distance the last jump or tween set, which the push moves from.
    private var cutDistance: Float = 1
    private var sinceCut: Float = 0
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

    init(seed: UInt32) {
        random = Self.random(seed)
    }

    private static func random(_ seed: UInt32) -> SeededRandom {
        SeededRandom(seed: seed ^ 0x5A17_C0DE)
    }

    /// A new track's seed: the cuts' randomness starts over, and a running sequence ends and
    /// eases back, so the camera doesn't hold the old track's view or jump in one frame.
    mutating func reseed(_ seed: UInt32) {
        random = Self.random(seed)
        waiting = false
        endSequence()
        restBeats = 0
        density = 0
    }

    /// Ends a running sequence, easing back to the front view: on a new track, and on a seek,
    /// after which the sequence's beats would land off the bar.
    mutating func endSequence() {
        guard activeSequence != nil else { return }
        finishSequence()
    }

    /// Ends the running sequence, easing back, and starts the rest its cuts earned.
    private mutating func finishSequence() {
        activeSequence = nil
        let dense = 60 * density / Self.aimedCuts
        restBeats = Int((Float(sequenceCuts) * Self.restPerCut * dense).rounded())
        sequenceCuts = 0
        startReturnTween()
    }

    /// Whether music this hard and calm runs rhythmic jump sequences at all.
    static func cuts(hardness: Float, calm: Float) -> Bool {
        calm < LookDirector.calmLooks
            && TrackCharacter.smooth(hardness, LookDirector.hardCuts) >= 0.5
    }

    /// Wraps an angle in radians into `(-π, π]`.
    package static func wrapAngle(_ angle: Float) -> Float {
        var wrapped = angle.truncatingRemainder(dividingBy: 2 * .pi)
        if wrapped > .pi { wrapped -= 2 * .pi }
        if wrapped <= -.pi { wrapped += 2 * .pi }
        return wrapped
    }

    /// The frame for a step of `dt` at `moment`, cutting or tweening by `rate`, 0 for off.
    package mutating func step(dt: Float, moment: Moment, rate: Float) -> Frame {
        seconds += dt
        sinceCut += dt
        frame.cut = false
        guard rate > 0 else {
            frame = Frame()
            cutDistance = 1
            activeSequence = nil
            waiting = false
            sequenceCuts = 0
            restBeats = 0
            tween = nil
            return frame
        }
        let isHard = Self.cuts(hardness: moment.hardness, calm: moment.calm)
        cutting += ((isHard ? 1 : 0) - cutting) * SongCues.share(dt, Self.cuttingSeconds)
        let cadence =
            moment.burst || moment.beatsSinceBurst < Self.afterBurstBeats
            || moment.preparation >= Self.preparing
        let blocked = cadence || moment.holding

        if blocked || !isHard { endSequence() }
        if !isHard || cadence { waiting = false }
        if moment.beatBegan, restBeats > 0 { restBeats -= 1 }
        let rested = restBeats == 0

        if !isHard {
            if moment.sectionStart, !blocked, tween == nil, random.next() < rate {
                startGentleTween(calm: moment.calm)
            } else if tween == nil {
                let share = SongCues.share(dt, Self.cuttingSeconds)
                cutDistance += (1 - cutDistance) * share
                frame.elevation -= frame.elevation * share
            }
        } else if moment.holding {
            if moment.downbeat, !cadence, !waiting, rested,
                random.next() < (moment.sectionStart ? rate : 0.5 * rate)
            {
                waiting = true
            }
        } else if !blocked {
            if waiting {
                if moment.barLine {
                    waiting = false
                    startSequence()
                }
            } else if var sequence = activeSequence {
                if moment.beatBegan {
                    sequence.beatIndex += 1
                    if sequence.beatIndex >= sequence.totalBeats {
                        finishSequence()
                    } else {
                        applySequenceBeat(sequence)
                        activeSequence = sequence
                    }
                }
            } else if moment.downbeat {
                if rested, random.next() < (moment.sectionStart ? rate : 0.5 * rate) {
                    if moment.barLine { startSequence() } else { waiting = true }
                } else if moment.sectionStart {
                    startGentleTween(calm: moment.calm)
                }
            }
        }

        if frame.cut { sequenceCuts += 1 }
        density += ((frame.cut ? 1 : 0) - density * dt) / Self.densitySeconds
        advanceTween(dt: dt)

        // Between cuts the camera closes in, eased out over the push; music that doesn't cut
        // swings slowly in and out instead.
        let x = min(sinceCut / Self.pushSeconds, 1)
        let pushed = 1 - Self.push * x * (2 - x)
        let swing = 1 - Self.calmPush * (0.5 - 0.5 * cos(2 * .pi * seconds / Self.calmPushSeconds))
        frame.distance = cutDistance * (swing + (pushed - swing) * cutting)
        return frame
    }

    private mutating func startSequence() {
        let sequence = makeSequence()
        applySequenceBeat(sequence)
        activeSequence = sequence
        tween = nil
    }

    private mutating func makeSequence() -> Sequence {
        let lengthIndex = min(
            Int(random.next() * Float(Self.sequenceLengths.count)),
            Self.sequenceLengths.count - 1)
        let pattern: Pattern = random.next() < 0.55 ? .nudgeAndFlip : .everyFourBeats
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

    private mutating func applySequenceBeat(_ sequence: Sequence) {
        let beatInBar = sequence.beatIndex % 4
        switch sequence.pattern {
        case .nudgeAndFlip:
            frame.cut = true
            sinceCut = 0
            if beatInBar < 3 {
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
        case .everyFourBeats:
            guard beatInBar == 0 else { return }
            frame.cut = true
            sinceCut = 0
            let turn = (1 + random.next()) / 3 * 2 * .pi
            frame.angle = Self.wrapAngle(frame.angle + (random.next() < 0.5 ? turn : -turn))
            frame.elevation = (random.next() * 2 - 1) * Self.maxElevation
            cutDistance =
                Self.distances.lowerBound
                + (Self.distances.upperBound - Self.distances.lowerBound) * random.next()
        }
    }

    private mutating func startGentleTween(calm: Float) {
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let duration =
            (Self.tweenSeconds.lowerBound
                + (Self.tweenSeconds.upperBound - Self.tweenSeconds.lowerBound) * random.next())
            * (1 + (Self.calmTweenStretch - 1) * gate)
        let turn =
            (0.35 + 0.5 * random.next()) * .pi * (random.next() < 0.5 ? 1 : -1)
            * (1 - (1 - Self.calmTurn) * gate)
        let targetElevation = (random.next() * 2 - 1) * Self.gentleElevation
        let targetDistance: Float = 0.85 + 0.3 * random.next()
        tween = Tween(
            fromAngle: frame.angle, deltaAngle: turn, fromElevation: frame.elevation,
            toElevation: targetElevation, fromDistance: cutDistance, toDistance: targetDistance,
            duration: duration)
    }

    private mutating func startReturnTween() {
        let duration = (Self.tweenSeconds.lowerBound + Self.tweenSeconds.upperBound) * 0.5
        tween = Tween(
            fromAngle: frame.angle, deltaAngle: 0, fromElevation: frame.elevation,
            toElevation: 0, fromDistance: cutDistance, toDistance: 1, duration: duration)
    }

    private mutating func advanceTween(dt: Float) {
        guard var active = tween else { return }
        active.elapsed = min(active.elapsed + dt, active.duration)
        let progress = active.elapsed / max(active.duration, 1e-4)
        let eased = progress * progress * (3 - 2 * progress)
        frame.angle = Self.wrapAngle(active.fromAngle + active.deltaAngle * eased)
        frame.elevation = active.fromElevation + (active.toElevation - active.fromElevation) * eased
        cutDistance = active.fromDistance + (active.toDistance - active.fromDistance) * eased
        tween = active.elapsed >= active.duration ? nil : active
    }
}
