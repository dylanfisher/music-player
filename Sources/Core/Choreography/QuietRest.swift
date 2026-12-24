import Foundation

/// Calm that comes from the quiet (ADR 0548, plan entry 4ac's D): quiet music may let the flock
/// slow toward rest, dim and draw in, while a few of its particles go on. How far it goes follows
/// how quiet the music is against the track's own loudest, for how long, and what the look and
/// chance draw, so some calms settle deep, some barely, and some keep drifting. The particles
/// settle one patch after another, each keeping its velocity, and take less and less time in a
/// long calm's waves, so it is never one still picture. Nothing here reads what comes next, and
/// nothing of a swell reads this: what has settled only has more room to move. The light keeps
/// `leastLight` of itself, and the body `leastReach` of its size. Values in, values out. At
/// Settle in Quiet 0 nothing changes.
package struct QuietRest {
    /// The loudness, against the track's own loudest, under which the music is wholly quiet and
    /// over which it isn't.
    static let quiets: ClosedRange<Float> = 0.14...0.42
    /// The least a track's loudest counts as, so a track that is all quiet still reads quiet; and
    /// the seconds the loudest falls over.
    static let leastPeak: Float = 0.3
    static let peakSeconds: Float = 150
    /// The share of the quiet that drums still playing take away, whose hits need a moving body.
    static let drumsKeep: Float = 0.75
    /// The draw a calm settles from, not at all to whole: under a fifth of calms hardly do.
    static let draws: ClosedRange<Float> = 0.15...0.75
    /// How far the look's own lean counts in the draw, and a fast look's keeps it moving.
    static let looks: Float = 0.35
    static let paced: ClosedRange<Float> = 1...1.8
    /// The seconds a calm takes to settle, drawn, and to wake on music that isn't calm and is.
    static let settles: ClosedRange<Float> = 1.6...7
    static let wakes: (free: Float, calm: Float) = (0.3, 1.8)
    /// In one long calm: the seconds until it draws again, and of the slow wave it eases by, and
    /// how much of it the wave takes.
    static let again: ClosedRange<Float> = 24...70
    static let waves: ClosedRange<Float> = 18...50
    static let wave: Float = 0.45
    /// How slow a settled particle goes, as a share of its speed, and the share of the flock that
    /// goes on.
    static let leasts: ClosedRange<Float> = 0.08...0.25
    static let movers: ClosedRange<Float> = 0.07...0.22
    /// What a whole rest leaves of the light and the body's reach, at the most it draws.
    /// The light is deep because threads held out of the knots they would draw into cover more
    /// of the picture, which by itself made a settled flock the brighter one.
    static let leastLight: Float = 0.35
    /// The directed light over which a rest dims at all, and dims whole, so a look that is dark
    /// already doesn't go black.
    static let dimmable: ClosedRange<Float> = 0.35...1
    static let leastReach: Float = 0.86
    static let drift: Float = 0.12
    static let salt: UInt32 = 0x0548_CA13

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the flock has settled, 0 to 1.
        package var amount: Float = 0
        /// The share of its speed a settled particle keeps, and of the flock that goes on.
        package var least: Float = 0
        package var movers: Float = 0
        /// The seed of the patches it settles in, and how far they have drifted.
        package var seed: Float = 0
        package var drifted: Float = 0
        /// What the light and the body's reach are multiplied by.
        var light: Float = 1
        var reach: Float = 1

        package init() {}
        package var description: String { amount > 0 ? "at rest \(amount)" : "no rest" }
    }

    /// What a step reads of the music and the look.
    struct Moment {
        /// How loud the music is now, on the track's own range, 0 to 1, and whether that range is
        /// the whole track's, from its map, or only what has been heard.
        var loud: Float
        var isMapped = false
        /// How far drums are playing.
        var drums: Float = 0
        var calm: Float = 0
        /// The look's number, and how fast it goes against others.
        var look = 0
        var pace: Float = 1
        /// The share of the flock something else holds.
        var giveWay: Float = 0
    }

    private(set) var frame = Frame()
    /// How deep this calm settles.
    private(set) var depth: Float = 0
    private var peak: Float = 0
    private var value: Float = 0
    private var isQuiet = false
    private var settle: Float = 3
    private var (dims, draws): (Float, Float) = (0, 0)
    private var left: Float = 0
    private var (period, phase): (Float, Float) = (30, 0)
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    /// Steps `dt` at `moment` in the track of `seed`.
    mutating func step(_ moment: Moment, seed: UInt32, dt: Float) {
        if seed != self.seed {
            (self.seed, random) = (seed, SeededRandom(seed: seed ^ Self.salt))
            (peak, isQuiet) = (0, false)
        }
        guard dt > 0 else { return }
        peak = max(peak * exp(-dt / Self.peakSeconds), moment.loud)
        let loudness = moment.loud / (moment.isMapped ? 1 : max(peak, Self.leastPeak))
        let quiet =
            (1 - TrackCharacter.smooth(loudness, Self.quiets))
            * (1 - Self.drumsKeep * min(moment.drums, 1))
        left -= dt
        if quiet > 0.3, !isQuiet || left <= 0 {
            draw(moment, seed: seed, fresh: !isQuiet)
            isQuiet = true
        } else if quiet < 0.1 {
            isQuiet = false
        }
        phase += 2 * .pi * dt / period
        let eased = 1 - Self.wave * (0.5 - 0.5 * cos(phase))
        let target = quiet * depth * eased * (1 - min(max(moment.giveWay, 0), 1))
        let wakes = Self.wakes.free + (Self.wakes.calm - Self.wakes.free) * moment.calm
        value += (target - value) * SongCues.share(dt, target > value ? settle : wakes)
        frame.drifted += Self.drift * dt
        frame.amount = value
        frame.light = 1 - (1 - Self.leastLight) * dims * value
        frame.reach = 1 - (1 - Self.leastReach) * draws * value
        if target == 0, value < 0.004 { (frame, value) = (Frame(), 0) }
    }

    private static func drawn(_ range: ClosedRange<Float>, _ random: inout SeededRandom) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
    }

    /// Draws how this calm goes. One that goes on only draws its depth and pace, since other
    /// patches or movers would start and stop particles at once.
    private mutating func draw(_ moment: Moment, seed: UInt32, fresh: Bool) {
        var own = SeededRandom(seed: seed ^ Self.salt ^ UInt32(truncatingIfNeeded: moment.look))
        let lean = own.next()
        let chance = (1 - Self.looks) * random.next() + Self.looks * lean
        depth =
            TrackCharacter.smooth(chance, Self.draws)
            * (1 - 0.5 * TrackCharacter.smooth(moment.pace, Self.paced))
        settle = Self.drawn(Self.settles, &random)
        left = Self.drawn(Self.again, &random)
        guard fresh, value < 0.05 else { return }
        (period, phase) = (Self.drawn(Self.waves, &random), 0)
        (dims, draws) = (0.5 + 0.5 * random.next(), random.next())
        frame.least = Self.drawn(Self.leasts, &random)
        frame.movers = Self.drawn(Self.movers, &random)
        frame.seed = 40 * random.next()
    }
}

extension Director {
    /// Steps the rest quiet music brings (`QuietRest`) at the map's `position`, nil with none, and
    /// gives `direction` its frame, light and reach. At Settle in Quiet 0 nothing steps.
    mutating func stepQuietRest(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = min(base.float(.quietRest), 1)
        guard lever > 0 else {
            if resting.frame != .init() { resting = QuietRest() }
            return
        }
        // A loud part that reads quiet is no rest (ADR 0555).
        let mapped = position.flatMap { at in
            plan.map { plan in
                let heard = plan.map.frame(at: at).intensity
                return heard + plan.fierce.lift(at: at, lever: plan.fierceLever) * (1 - heard)
            }
        }
        resting.step(
            QuietRest.Moment(
                loud: mapped ?? intensity.fast, isMapped: mapped != nil,
                drums: heardKick.presence.heard * heardKick.presence.part, calm: shown.calm,
                look: looks.changes,
                pace: looks.shape.pace,
                giveWay: max(heldShare(direction), direction.dropAct.amount, isIdle ? 1 : 0)),
            seed: trackSeed, dt: dt)
        let frame = resting.frame
        direction.resting = frame
        direction.resting.amount *= lever
        guard frame.amount > 0 else { return }
        let room = TrackCharacter.smooth(direction.light, QuietRest.dimmable)
        direction.light *= 1 - lever * room * (1 - frame.light)
        direction.ambience.reach *= 1 - lever * (1 - frame.reach)
    }
}
