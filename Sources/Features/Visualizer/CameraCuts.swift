import Foundation

/// The camera's cuts and pushes (ADR 0250), beside the drift. Hard music can cut, in one
/// frame, on a phrase's downbeat to another side, height or distance, and the camera pushes in
/// slowly between cuts; music that doesn't cut, calm music among it, swings slowly in and out
/// instead. With the song's map a section's start is preferred: a phrase's downbeat inside a
/// section cuts at half its chance. A cut never lands with a burst or a comet, so not on a
/// drop's first beat, nor within `afterBurstBeats` of a burst, nor while the flock gathers for
/// a planned one, since those move the picture themselves. Values in, values out; its
/// randomness is seeded by the track, apart from the director's, so turning the cuts on
/// doesn't change the looks.
struct CameraCuts {
    /// What the renderer takes each frame: added to the orbit's angle, the share of the way to
    /// looking down from above, what the camera's distance is multiplied by, and whether the
    /// camera cut this frame, after which the trails start over.
    struct Frame: Equatable {
        var angle: Float = 0
        var above: Float = 0
        var distance: Float = 1
        var cut = false
    }

    /// What the director tells it about this frame.
    struct Moment {
        /// A phrase's downbeat began this frame, and whether a section of the map starts there.
        var downbeat = false
        var sectionStart = false
        /// A burst or a comet fired this frame, beats since the last burst, and how far the
        /// flock is prepared for a planned event.
        var burst = false
        var beatsSinceBurst = Float.infinity
        var preparation: Float = 0
        /// The track's hardness and calm, as shown.
        var hardness: Float = 0
        var calm: Float = 0
    }

    /// A cut lands no sooner than this many beats after a burst.
    static let afterBurstBeats: Float = 8
    /// The preparation over which the flock is gathering for a planned event.
    static let preparing: Float = 0.05
    /// How far a push closes in, as a share of the distance, over `pushSeconds`; music that
    /// doesn't cut swings in and out by `calmPush` over `calmPushSeconds`.
    static let push: Float = 0.25
    static let pushSeconds: Float = 30
    static let calmPush: Float = 0.12
    static let calmPushSeconds: Float = 90
    /// The distances a cut picks between, as shares of the directed distance, and the most it
    /// rises toward looking down.
    static let distances: ClosedRange<Float> = 0.7...1.3
    static let highest: Float = 0.6

    private(set) var frame = Frame()
    private var random: SeededRandom
    /// The distance and height the last cut set, which the push moves from.
    private var cutDistance: Float = 1
    private var sinceCut: Float = 0
    private var seconds: Float = 0
    /// How far the camera follows the cuts' push rather than the slow swing, eased over
    /// `cuttingSeconds` as the character changes.
    private var cutting: Float = 0
    static let cuttingSeconds: Float = 10

    init(seed: UInt32) {
        random = Self.random(seed)
    }

    private static func random(_ seed: UInt32) -> SeededRandom {
        SeededRandom(seed: seed ^ 0x5A17_C0DE)
    }

    /// A new track's seed: only the cuts' randomness starts over, so the camera stays where it
    /// is instead of jumping back to the front in one frame.
    mutating func reseed(_ seed: UInt32) {
        random = Self.random(seed)
    }

    /// Whether music this hard and calm cuts at all: hard, by the looks' range, and not calm.
    static func cuts(hardness: Float, calm: Float) -> Bool {
        calm < LookDirector.calmLooks
            && TrackCharacter.smooth(hardness, LookDirector.hardCuts) >= 0.5
    }

    /// The frame for a step of `dt` at `moment`, cutting on its downbeat by `rate`, the chance
    /// a section's start cuts, 0 for no cuts or pushes at all.
    mutating func step(dt: Float, moment: Moment, rate: Float) -> Frame {
        seconds += dt
        sinceCut += dt
        frame.cut = false
        guard rate > 0 else {
            frame = Frame()
            cutDistance = 1
            return frame
        }
        let cuts = Self.cuts(hardness: moment.hardness, calm: moment.calm)
        cutting += ((cuts ? 1 : 0) - cutting) * SongCues.share(dt, Self.cuttingSeconds)
        if !cuts {
            let share = SongCues.share(dt, Self.cuttingSeconds)
            cutDistance += (1 - cutDistance) * share
            frame.above -= frame.above * share
        }
        if cuts, moment.downbeat,
            !moment.burst, moment.beatsSinceBurst >= Self.afterBurstBeats,
            moment.preparation < Self.preparing,
            random.next() < (moment.sectionStart ? rate : 0.5 * rate)
        {
            frame.cut = true
            sinceCut = 0
            // Another side, a third to two thirds of the way around, so the cut reads as one.
            let turn = (1 + random.next()) / 3 * 2 * .pi
            frame.angle = (frame.angle + (random.next() < 0.5 ? turn : -turn))
                .truncatingRemainder(dividingBy: 2 * .pi)
            frame.above = random.next() < 0.6 ? 0 : Self.highest * random.next()
            cutDistance =
                Self.distances.lowerBound
                + (Self.distances.upperBound - Self.distances.lowerBound) * random.next()
        }
        // Between cuts the camera closes in, eased out over the push; music that doesn't cut
        // swings slowly in and out instead.
        let x = min(sinceCut / Self.pushSeconds, 1)
        let pushed = 1 - Self.push * x * (2 - x)
        let swing = 1 - Self.calmPush * (0.5 - 0.5 * cos(2 * .pi * seconds / Self.calmPushSeconds))
        frame.distance = cutDistance * (swing + (pushed - swing) * cutting)
        return frame
    }
}
