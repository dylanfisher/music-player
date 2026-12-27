import Foundation

/// How a new form takes up the flock (ADR 0639, plan entry 39 B): it starts where hits land and is
/// handed on from place to place (`FormSpreadField`). This is how much of the flock has it; where it
/// has is the field's. The music leads the pace in place of a drawn curve and pauses (`MingleHold`):
/// hits push it on by their size, a part louder than those before it carries it, and a quieter one lets
/// it stall or gives places back. The longer it has gone on the less the music may hold it up, so it
/// always ends. Values in, values out.
struct FormSpread: Equatable, Sendable {
    /// What the music gives it, which the director goes on hearing between changes.
    struct Heard: Equatable, Sendable {
        /// What is left of the hits' push, and how loud the part is over those before it.
        var push: Float = 0
        var lift: Float = 0
        /// The part's energy, and what has been usual lately.
        private var energy: Float?
        private var usual: Float = 0
        /// How far the music leads, 0 for an even pace.
        var lever: Float = 0

        /// Hears `dt` seconds of a part of `energy`, with a hit of size `hit` starting now, 0 for none.
        mutating func hear(energy now: Float, hit: Float, lever: Float, dt: Float) {
            self.lever = min(max(lever, 0), 1)
            guard dt > 0 else { return }
            let was = energy ?? now
            if energy == nil { usual = now }
            let eased = was + (now - was) * SongCues.share(dt, FormSpread.easeSeconds)
            energy = eased
            usual += (eased - usual) * SongCues.share(dt, FormSpread.usualSeconds)
            lift = eased - usual
            push *= exp(-dt / FormSpread.pushSeconds)
            push += (FormSpread.push - push) * FormSpread.bite * min(max(hit, 0), 1)
        }

        /// The pace, 1 for the change's own: under 0 it gives places back.
        var pace: Float {
            let part = min(FormSpread.even + FormSpread.lifts * lift, FormSpread.fastest)
            let led = max(part, FormSpread.back) + push
            return 1 + lever * (led - 1)
        }
    }

    /// The pace with no hits in a part as loud as those before it, what a louder or a quieter part
    /// moves it by, and the fastest that carries it and gives places back.
    static let even: Float = 0.7
    static let lifts: Float = 3
    static let fastest: Float = 1.4
    static let back: Float = -0.5
    /// The most the hits add to the pace, the share of what is left of that a full one does, and the
    /// seconds it is spent over: steady kicks take about the length drawn.
    static let push: Float = 0.9
    static let bite: Float = 0.45
    static let pushSeconds: Float = 0.7
    /// The seconds the energy is eased over and what is usual follows it over.
    static let easeSeconds: Float = 0.6
    static let usualSeconds: Float = 14
    /// How much of the flock a form starts and ends as though it had, so neither end takes forever.
    static let foot: Float = 0.1
    /// The longest it takes, over the length drawn for it, where the track leaves it the time, and
    /// that in seconds; and the share of it over which the music loses its hold.
    static let longest: Float = 1.8
    static let longestSeconds: Float = 120
    static let closing: ClosedRange<Float> = 0.5...0.85

    /// How much of the flock has the new form, 0 to 1.
    private(set) var share: Float = 0
    /// The seconds it has run, those drawn for it and the most it may take.
    private(set) var elapsed: Float = 0
    private(set) var seconds: Float
    private(set) var most: Float

    /// A spread drawn to take `seconds`; with `ends` it has no longer.
    init(seconds: Float, ends: Bool) {
        let drawn = max(seconds, 1e-3)
        self.seconds = drawn
        most = ends ? drawn : max(drawn, min(Self.longest * drawn, Self.longestSeconds))
    }

    /// Ends it within `most` seconds of its start.
    mutating func shorten(to most: Float) {
        self.most = min(self.most, max(most, 1e-3))
        seconds = min(seconds, self.most)
    }

    /// Goes on for `dt` as the music `heard` has it, or over at most `fastest` seconds.
    mutating func step(dt: Float, heard: Heard, fastest: Float? = nil) {
        guard dt > 0, share < 1 else { return }
        elapsed += dt
        // Handed on at its border: slow while few have it and while few are left.
        let border = (share + Self.foot) * (1 + Self.foot - share)
        let whole = 2 * log((1 + Self.foot) / Self.foot) / (1 + 2 * Self.foot)
        var rate = whole / seconds * border * heard.pace
        // What closes it by the end of its time, with nothing left to do as that comes.
        let left = most - elapsed
        let due = 2 * (1 - share) / max(left, dt)
        let closes = TrackCharacter.smooth(elapsed / most, Self.closing)
        rate = max(rate, rate + (due - rate) * closes)
        if let fastest { rate = max(rate, 1 / max(fastest, 1e-3)) }
        share = left <= 0 ? 1 : min(max(share + rate * dt, 0), 1)
        if share > 0.9995 { share = 1 }
    }
}

extension Director {
    /// Starts, for the mingle `next` starts now if it starts one, a spread the music leads; at Form
    /// Spread 0 its drawn curve and pauses (`holdMingle`). Out of `changeLook`'s frame.
    @inline(never) mutating func leadMingle(_ next: inout LookDirector, base: TuningValues) {
        guard base.float(.formSpread) > 0 else { return holdMingle(&next, base: base) }
        guard next.mingles, next.progress == 0 else { return }
        // Where the track cuts on phrases the next cut waits for it.
        let cuts = TrackCharacter.smooth(
            part.mixed(character.traits).hardness, LookDirector.hardCuts)
        next.spreadMingle(FormSpread(seconds: next.seconds, ends: cuts > 0.5))
    }

    /// Hears what the next step's spread runs by. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func hearFormSpread(
        _ direction: Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        looks.heard.hear(
            energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
            hit: max(direction.kickWave, direction.flash.size), lever: base.float(.formSpread),
            dt: dt)
    }
}
