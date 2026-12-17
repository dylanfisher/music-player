import Foundation

/// Soft looks as short visits on sharp music (ADR 0426). The owner, on a sharp minimal techno
/// track: "the shape needs to come back into focus more often". A soft look, a free one (the
/// field, the cells, the vortex, the shells, the ribbons) or the sheets seen from inside them,
/// draws no hard edge, so on music the focal shell reads as sharp (`FocalShell.sharpness`) it
/// holds only a few bars, the sharper the fewer, the picks weigh it less, and the free flock's
/// band (`FreeTime`) aims for less of it: it comes as a brief contrast, not the body of the
/// track. Under `sharpness`' start nothing changes. Values in, values out.
struct SoftVisits {
    /// The music's sharpness at which the rule starts and at which it holds whole.
    static let sharpness: ClosedRange<Float> = 0.4...0.7
    /// The bars a soft look holds at most where the rule starts, and where it holds whole.
    static let bars: (start: Float, whole: Float) = (16, 4)
    /// What a free look's weight in a pick is multiplied by where the rule holds whole.
    static let pickWeight: Float = 0.25
    /// What the free flock's aims (`FreeTime.aim`, `FreeTime.cellsAim`) are multiplied by
    /// where the rule holds whole.
    static let aimShare: Float = 0.3
    /// The seconds the rule follows the music over, so a fill doesn't end a visit.
    static let easeSeconds: Float = 4

    /// Whether `look` is soft: free, or the sheets seen from inside.
    static func isSoft(_ look: Look) -> Bool {
        Formation.free.contains(look.formation)
            || look.formation == .sheets
                && look.camera == .inside
    }

    /// How far the rule holds, 0 to 1, eased.
    private(set) var reach: Float = 0
    /// The seconds the soft look on screen has held, 0 in another.
    private(set) var stretch: Float = 0
    /// A bar's seconds at the music's tempo.
    private(set) var barSeconds: Float = 2
    /// The seconds since the music last rested, in a breakdown or a quiet part: a
    /// soft look there is the chosen moment before the music comes back, and a change in the
    /// bars after it would hold back the burst of its return.
    private(set) var sinceRest: Float = .infinity
    /// The bars after a rest no visit ends in.
    static let restBars: Float = 2

    /// Takes the music's `sharpness`, a bar's `seconds` and whether it is `resting` over `dt`.
    mutating func hear(sharpness: Float, barSeconds seconds: Float, resting: Bool, dt: Float) {
        sinceRest = resting ? 0 : sinceRest + max(dt, 0)
        let span = Self.sharpness.upperBound - Self.sharpness.lowerBound
        let aim = min(max((sharpness - Self.sharpness.lowerBound) / span, 0), 1)
        reach += (aim - reach) * (1 - exp(-max(dt, 0) / Self.easeSeconds))
        barSeconds = max(seconds, 0.1)
    }

    /// Counts `dt` seconds of a look, `soft` or not; with `hidden`, none.
    mutating func step(dt: Float, soft: Bool, hidden: Bool) {
        guard !hidden else { return }
        stretch = soft ? stretch + max(dt, 0) : 0
    }

    /// The seconds a soft look holds at most now; nil where the rule doesn't hold.
    var cap: Float? {
        guard reach > 0 else { return nil }
        return (Self.bars.start + (Self.bars.whole - Self.bars.start) * reach) * barSeconds
    }

    /// Whether the soft look on screen is due to change on this bar's downbeat: within half a
    /// bar of its cap, so the change lands on the downbeat nearest it; never while the music
    /// rests nor in the `restBars` after.
    var isOver: Bool {
        guard let cap, stretch > 0, sinceRest >= Self.restBars * barSeconds else { return false }
        return stretch >= cap - barSeconds / 2
    }

    /// Whether the soft look on screen has held half its cap: a change now leaves the visit,
    /// whatever the pick's reason, instead of going to another soft look that would hold it on
    /// past the cap. With the cast off every pick draws from all the free looks, and a cut or a
    /// section's pick lands on one often.
    var isSpent: Bool {
        guard let cap, stretch > 0 else { return false }
        return stretch >= cap / 2
    }

    /// What `formation`'s weight in a pick is multiplied by: less for a free look, the more
    /// the sharper the music, and none once the visit is spent.
    func weight(_ formation: Formation) -> Float {
        guard Formation.free.contains(formation) else { return 1 }
        return isSpent ? 0 : 1 - (1 - Self.pickWeight) * reach
    }

    /// What the free flock's aims are multiplied by.
    var aimScale: Float { 1 - (1 - Self.aimShare) * reach }
}
