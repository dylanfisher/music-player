import Foundation

/// The director holding the frame's focus figure in its band (99u2 slice 5, ADR 0271). It reads
/// the live figure's Gini index, which arrives about twice a second, a frame or more late and
/// noisy, eases it, and leans the direction toward the band over seconds. Under the band's
/// floor, an even field with nowhere to look, it gathers the light: a lower lit share for the
/// calm push, stronger haze banks, less spread and a stronger pull to the orbs. Over its
/// ceiling, one small object alone, it opens up: a higher lit share, more spread, a weaker
/// pull. Inside the band it does nothing. It gives way to whatever owns the picture while it
/// runs: a takeover, a field, a macro-event, a drop's move or lead-in, and a burst and the beats
/// after it. While two looks mingle it holds still, neither pushing further nor letting go: a
/// calm track's drifts mingle for most of its length, so giving way to them would leave the
/// calm push it leans on with nothing. At a Focus hold of 0, or with no figure arriving, it
/// changes nothing.
/// It doesn't start over with a track or a seek: it reads the picture, which carries on across
/// both.
struct FocusHold {
    /// How far under the floor, or over the ceiling, the eased figure is when the lean is
    /// whole. The floor's span is wide so the push is proportional over the range the corpus's
    /// flat stretches cover (0.21 to 0.4); the ceiling's is narrow, as the Gini index of 576
    /// cells stops at 0.998.
    static let gatherSpan: Float = 0.2
    static let openSpan: Float = 0.04
    /// How long the figure's reading and the lean take to follow, in seconds. The lean is the
    /// slower, so the picture has time to answer before the push grows: the loop doesn't swing.
    static let readSeconds: Float = 3
    /// A reading this many seconds old, its counting stopped, lets the lean go.
    static let staleSeconds: Float = 3
    static let leanSeconds: Float = 10
    /// How long the give-way takes to come in and to go, in seconds: in nearly at once, as the
    /// events it gives way to start, and out slowly after they end.
    static let yieldIn: Float = 0.25
    static let yieldOut: Float = 4
    /// What a whole lean moves. Gathering: the calm push's lit share times (1 − `litGive`),
    /// 0.8 to 0.48 at the default; the haze banks times (1 + `bankGain`); `gatherSpread` off
    /// the spread and the orbs' pull times (1 + `gatherPull`). Opening: the lit share times
    /// (1 + `litRaise`), at most `highestLit`; `openSpread` onto the spread and the pull times
    /// (1 − `openPull`). The spread and the orbs' pull are the values a sweep found changing
    /// the picture (`LayerAnswers`); at four times the pull the flock closed into a ball, so
    /// the gathering stops at two.
    static let litGive: Float = 0.4
    static let litRaise: Float = 0.2
    static let highestLit: Float = 0.95
    static let bankGain: Float = 0.5
    static let gatherSpread: Float = 0.25
    static let openSpread: Float = 0.25
    static let gatherPull: Float = 1
    static let openPull: Float = 0.5

    /// The figure's Gini index, eased; nil before the first figure. A step without one keeps
    /// it, so a black frame's or a skipped count's next figure eases in from it.
    private(set) var reading: Float?
    /// The seconds since the last figure.
    private(set) var age: Float = .infinity
    /// How far the hold leans, −1 (open whole) to 1 (gather whole), times the panel's
    /// strength.
    private(set) var lean: Float = 0
    /// How much it gives way now, 0 to 1.
    private(set) var yield: Float = 0
    /// The lean as it acts on the direction: the lean less what it gives way.
    var shown: Float { lean * (1 - yield) }

    init() {}

    /// The lean the band asks of a figure `gini`, −1 to 1: 0 inside it.
    static func asked(_ gini: Float) -> Float {
        let band = FocusFigure.band
        let under = min(max((band.lowerBound - gini) / gatherSpan, 0), 1)
        let over = min(max((gini - band.upperBound) / openSpan, 0), 1)
        return under - over
    }

    /// How much the hold gives way, 0 to 1, to a takeover's, a field's and a macro-event's
    /// weights, a drop's move closing in or framing its form, a drop's lead-in and a burst
    /// within `CameraCuts.afterBurstBeats`.
    static func yielding(
        takeover: Float, field: Float, macro: Float, dropMove: Float, leadIn: Float,
        beatsSinceBurst: Float
    ) -> Float {
        let events = max(takeover, field, macro, dropMove, leadIn)
        let burst: Float = beatsSinceBurst < CameraCuts.afterBurstBeats ? 1 : 0
        return min(max(events, burst), 1)
    }

    /// Steps by `dt` with a new count's figure `gini`, nil for none, the panel's
    /// `strength`, the give-way `yielding` asks and whether two looks `mingle`. While it gives
    /// way, or a mingle runs, the lean holds where it was, since the figure then is the
    /// event's; at a strength of 0 it lets go even then.
    mutating func step(
        _ gini: Float?, dt: Float, strength: Float, yielding: Float, mingles: Bool = false
    ) {
        if let gini {
            // Eased by the time since the last figure, as the counts come at their own rate.
            let since = min(age, Self.staleSeconds) + dt
            reading =
                reading.map { $0 + (gini - $0) * SongCues.share(since, Self.readSeconds) }
                ?? gini
            age = 0
        } else {
            age += dt
        }
        let ease = yielding > yield ? Self.yieldIn : Self.yieldOut
        yield += (yielding - yield) * SongCues.share(dt, ease)
        let current = age <= Self.staleSeconds ? reading : nil
        let target = strength * (current.map(Self.asked) ?? 0)
        let moves: Float = mingles && strength > 0 ? 0 : 1 - yield
        lean += (target - lean) * SongCues.share(dt, Self.leanSeconds) * moves
    }

    /// The lit share the calm push holds the frame to, the panel's `share` at the hold's lean
    /// `shown`: lower to gather, higher to open, the same at 0.
    static func litShare(_ share: Float, shown: Float) -> Float {
        guard shown != 0 else { return share }
        return shown > 0
            ? share * (1 - litGive * shown) : min(share * (1 - litRaise * shown), highestLit)
    }

    /// What the haze banks are multiplied by at the lean `shown`.
    static func banks(shown: Float) -> Float { 1 + bankGain * max(shown, 0) }

    /// The spread and the orbs' pull on `direction` at the lean shown.
    func apply(to direction: inout Direction) {
        let shown = shown
        guard shown != 0 else { return }
        let gather = max(shown, 0)
        let open = max(-shown, 0)
        direction.spread = min(
            max(direction.spread - Self.gatherSpread * gather + Self.openSpread * open, 0), 1)
        let pull = Tune.orbAttraction.range
        direction.orbAttraction = min(
            max(
                direction.orbAttraction * (1 + Self.gatherPull * gather)
                    * (1 - Self.openPull * open), Float(pull.lowerBound)),
            Float(pull.upperBound))
    }
}

extension Director {
    /// The focus hold on `direction`, after every stage but the drop's move, with the last
    /// count's `focus` figure (`FocusHold`).
    mutating func holdFocus(
        _ direction: inout Direction, focus: FocusFigure?, dt: Float, base: TuningValues
    ) {
        let yielding = FocusHold.yielding(
            takeover: direction.look.shape.takeover, field: direction.field.weight,
            macro: direction.macro.weight, dropMove: max(dropMoves.closing, dropMoves.framing),
            leadIn: max(leadIn.build.value, leadIn.stop.value),
            beatsSinceBurst: sinceBurst / clock.beatSeconds)
        focusHold.step(
            focus?.gini, dt: dt, strength: base.float(.focusHold), yielding: yielding,
            mingles: direction.mingle.isActive)
        focusHold.apply(to: &direction)
    }
}
