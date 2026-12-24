import Foundation

/// How big answers lean toward the turn of a track's cycle (`SongCycle`, ADR 0545). Where the
/// cycle is sure, an answer set off by a level on another of its bars is likelier to be small, and
/// what it didn't spend goes into the one on the turn: a draw for each bar, never a ban. While
/// one waits, the flock tightens, so the picture reads as waiting. A turn on which nothing
/// swells lets that go in a breath, and the camera may start a slow move, beside the phrase's own
/// quiet event, which comes on the turn. Values in, values out.
struct TurnHold {
    /// The chance an answer off the turn waits where a swell comes on the next turn, and where
    /// none does: then it is the cycle's own, and holding it would read as a missed one.
    static let chance: Float = 0.75
    static let aloneChance: Float = 0.2
    /// The share of its size a held answer still gets, the share of the rest that the turn's
    /// gets, and the most it comes to, over the largest's 1.
    static let given: Float = 0.45
    static let carried: Float = 0.6
    static let most: Float = 1.2
    /// What a held comet or live burst leaves for the turn.
    static let live: Float = 0.3
    /// How near a turn, in bars, a swell is the turn's own.
    static let answers = 0.3
    /// The bars over which the flock tightens, and lets a wait go that nothing answered.
    static let tightenBars: Float = 0.5
    static let sighBars: Float = 1.2
    /// How far waiting draws the spread in, slows the flock and dims it, and how far the sigh
    /// spreads it.
    static let tighter: Float = 0.3
    static let slower: Float = 0.25
    static let dimmer: Float = 0.15
    static let sighs: Float = 0.3
    /// The chance the camera moves on a turn with no swell, and the bars it goes over.
    static let swayChance: Float = 0.5
    static let swayBars: Float = 2
    static let swayTurn: ClosedRange<Float> = 0.15...0.45
    private static let salt: UInt32 = 0x0545_7C1E

    /// What a step reads of the cycle: where it is, whether swells come on the last turn or
    /// about it and on the next, and how sure it is, times the lever.
    struct Moment {
        var place: SongCycle.Place
        var isAnswered: Bool
        var nextIsAnswered: Bool
        var lean: Float
    }

    private(set) var moment: Moment?
    /// What the held answers left for the turn, 0 to 1.
    private(set) var stored: Float = 0
    /// How far the flock is tightened, and how far the sigh has it, eased.
    private(set) var waiting: Float = 0
    private(set) var sigh: Float = 0
    private var sighAim: Float = 0
    private var turn: Int?

    /// Whether the last turn has a swell of its own, whose burst is the phrase's event.
    var isAnswered: Bool { moment?.isAnswered == true }

    /// How far a drop now is the turn's, 1, or another bar's, -1, as sure as the cycle; 0 with none.
    var side: Float { moment.map { $0.place.isTurn ? $0.lean : -$0.lean } ?? 0 }

    private static func draw(_ key: Int, seed: UInt32, _ stream: UInt32) -> SeededRandom {
        SeededRandom(
            seed: seed ^ salt ^ stream
                ^ (UInt32(truncatingIfNeeded: key + 1) &* 0x9E37_79B1))
    }

    /// Reads `moment` ahead of its step, for an answer that fires before it.
    mutating func follow(_ moment: Moment?) { self.moment = moment }

    /// Whether a big answer now waits for the turn: the same all through a bar.
    func waits(seed: UInt32) -> Bool {
        guard let moment, !moment.place.isTurn else { return false }
        var random = Self.draw(
            Int((moment.place.bar + SongCycle.near).rounded(.down)), seed: seed, 1)
        return random.next()
            < (moment.nextIsAnswered ? Self.chance : Self.aloneChance) * moment.lean
    }

    /// A swell or a drop of `size` now: what it is sized at, and whether it is held.
    mutating func take(_ size: Float, seed: UInt32) -> (size: Float, isHeld: Bool) {
        guard let moment else { return (size, false) }
        if waits(seed: seed) {
            stored = min(stored + (1 - Self.given) * size, 1)
            return (Self.given * size, true)
        }
        guard moment.place.isTurn, stored > 0 else { return (size, false) }
        let whole = min(size + Self.carried * stored, max(Self.most, size))
        stored = 0
        return (whole, false)
    }

    /// A live answer now, a comet or a burst the map doesn't name: whether it waits.
    mutating func holdsLive(seed: UInt32) -> Bool {
        guard waits(seed: seed) else { return false }
        stored = min(stored + Self.live, 1)
        return true
    }

    /// Steps to `moment`, nil with no cycle, and returns whether a turn began, and how far
    /// round the camera moves on it, 0 for not.
    mutating func step(_ moment: Moment?, seed: UInt32, dt: Float) -> (began: Bool, sway: Float) {
        self.moment = moment
        guard let moment else {
            (stored, sighAim, turn) = (0, 0, nil)
            waiting -= waiting * SongCues.share(dt, 0.5)
            sigh -= sigh * SongCues.share(dt, 0.5)
            if max(waiting, sigh) < 1e-3 { (waiting, sigh) = (0, 0) }
            return (false, 0)
        }
        let bar = Float(moment.place.barSeconds)
        let began = turn.map { moment.place.turn == $0 + 1 } == true
        turn = moment.place.turn
        var sway: Float = 0
        if began, !moment.isAnswered {
            (sighAim, stored) = (max(stored, sighAim), 0)
            var random = Self.draw(moment.place.turn, seed: seed, 2)
            if random.next() < Self.swayChance * moment.lean {
                let (range, side) = (Self.swayTurn, random.next() < 0.5 ? -1 : 1 as Float)
                sway =
                    side
                    * (range.lowerBound + (range.upperBound - range.lowerBound) * random.next())
            }
        }
        let aim = moment.lean * min(stored * 1.5, 1)
        // Let go at once by the swell it waited for.
        waiting +=
            (aim - waiting) * SongCues.share(dt, aim > waiting ? Self.tightenBars * bar : 0.1)
        sighAim -= sighAim * SongCues.share(dt, Self.sighBars * bar)
        sigh += (sighAim - sigh) * SongCues.share(dt, 0.4 * bar)
        if aim == 0, waiting < 1e-3 { waiting = 0 }
        if sighAim < 1e-3, sigh < 1e-3 { (sigh, sighAim) = (0, 0) }
        return (began, sway)
    }

    /// Draws the flock in while an answer waits, and lets it out in the sigh. A build's gathering
    /// `build` comes first.
    func apply(_ direction: inout Direction, build: Float) {
        guard waiting > 0 || sigh > 0 else { return }
        let tight = waiting * (1 - min(max(build, 0), 1))
        direction.spread = min(
            max(
                direction.spread - Self.tighter * tight + Self.sighs * sigh,
                Float(Tune.spread.range.lowerBound)), Float(Tune.spread.range.upperBound))
        direction.topSpeed *= 1 - Self.slower * tight
        direction.light *= 1 - Self.dimmer * tight
        direction.turnWait = tight
    }
}

extension Director {
    /// `event`, a planned one that fires now at `position`, as the cycle leans it: held back on
    /// another bar than the turn, larger on it.
    mutating func leaned(
        _ event: SongPlan.Event, at position: Double?, _ base: TuningValues
    ) -> SongPlan.Event {
        guard base.float(.turnHold) > 0, let position else { return event }
        dropMoves.turns.follow(turnMoment(at: position, base))
        var event = event
        let taken = dropMoves.turns.take(event.size, seed: trackSeed)
        if taken.isHeld { note("\(event.description): held for the turn") }
        (event.size, event.isHeld) = (taken.size, taken.isHeld)
        return event
    }

    /// Where `position` stands in the track's cycle, nil with none or Wait for the Turn at 0.
    private func turnMoment(at position: Double, _ base: TuningValues) -> TurnHold.Moment? {
        let lever = base.float(.turnHold)
        guard lever > 0, let plan, let cycle = plan.cycle, let place = cycle.place(at: position)
        else { return nil }
        func isAnswered(_ turn: Int) -> Bool {
            let at = position + (Double(turn * SongCycle.bars) - place.bar) * place.barSeconds
            return plan.events.contains {
                abs($0.seconds - at) <= TurnHold.answers * place.barSeconds
            }
        }
        return TurnHold.Moment(
            place: place, isAnswered: isAnswered(place.turn),
            nextIsAnswered: isAnswered(place.turn + 1), lean: cycle.sure * min(lever, 1))
    }

    /// Steps the cycle's hold at the map's `position` and returns whether a phrase began: on a turn
    /// in a cycle, else on the count of the clock's beats, one of which may have `began`.
    @inline(never) mutating func stepCycle(
        _ position: Double?, _ began: Bool, _ base: TuningValues, _ dt: Float
    ) -> Bool {
        let moment = (wasPlanning ? position : nil).flatMap { turnMoment(at: $0, base) }
        let stepped = dropMoves.turns.step(moment, seed: trackSeed, dt: dt)
        guard let moment else { return began && clock.beats % phraseBeats == 0 }
        if stepped.began, !moment.isAnswered {
            note("a turn with no swell" + (stepped.sway != 0 ? ", the camera moves" : ""))
            if stepped.sway != 0, base.float(.cameraCuts) > 0 {
                dropMoves.acts.sway(
                    stepped.sway, over: TurnHold.swayBars * Float(moment.place.barSeconds))
            }
        }
        return stepped.began
    }
}
