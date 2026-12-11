/// The band on the free flock's time (ADR 0275). The free looks, those with no shape and no
/// force of their own, the cells look among them, get a floor and a ceiling share of a track
/// and a cap on their longest stretch; the cells look gets a band and a cap of its own. It
/// counts the seconds each kind of look holds, weighs the director's next pick by where the
/// shares stand, and says when the look is due to change. Values in, values out.
struct FreeTime {
    /// The free looks' share of a track, and their longest stretch in seconds.
    static let share: ClosedRange<Float> = 0.15...0.35
    static let longest: Float = 60
    /// The cells look's share of a track, and its longest stretch.
    static let cellsShare: ClosedRange<Float> = 0.05...0.15
    static let cellsLongest: Float = 45
    /// The shares the picks and the changes steer for, inside the bands, since a change waits
    /// for a phrase's downbeat and a share moves on while it waits.
    static let aim: ClosedRange<Float> = 0.18...0.32
    static let cellsAim: ClosedRange<Float> = 0.07...0.12
    /// The seconds into a track before its shares count, since one look is all of its first
    /// seconds, and the fewest a look holds before a share ends it.
    static let settling: Float = 40
    static let leastHold: Float = 20
    /// What the cells look's weight is multiplied by under its aim.
    static let underCells: Float = 4

    private(set) var seconds: Float = 0
    private(set) var free: Float = 0
    private(set) var cells: Float = 0
    /// The free looks' stretch and the cells look's, now, and how long the look has held.
    private(set) var freeStretch: Float = 0
    private(set) var cellsStretch: Float = 0
    private(set) var held: Float = 0
    private var formation = Formation.ribbons

    init() {}

    /// Counts `dt` seconds of `formation`; with `hidden`, under a macro-event or a field
    /// takeover, none of them toward a share or a stretch.
    mutating func step(dt: Float, formation: Formation, hidden: Bool = false) {
        if formation != self.formation { (self.formation, held) = (formation, 0) }
        guard dt > 0 else { return }
        held += dt
        guard !hidden else { return }
        let isFree = Formation.free.contains(formation)
        seconds += dt
        free += isFree ? dt : 0
        cells += formation == .cells ? dt : 0
        freeStretch = isFree ? freeStretch + dt : 0
        cellsStretch = formation == .cells ? cellsStretch + dt : 0
    }

    /// The free looks' share of the track so far, and the cells look's; nil while settling.
    var freeShare: Float? { seconds >= Self.settling ? free / seconds : nil }
    var cellsShareNow: Float? { seconds >= Self.settling ? cells / seconds : nil }

    /// What the director's weight for `formation` is multiplied by at the next pick.
    func weight(_ formation: Formation) -> Float {
        let isFree = Formation.free.contains(formation)
        // A free stretch past half its cap goes to a shape or a formation next.
        if isFree && freeStretch > Self.longest / 2 { return 0 }
        var weight: Float = 1
        if let share = freeShare {
            if share < Self.aim.lowerBound && !isFree { return 0 }
            if share > Self.aim.upperBound && isFree { return 0 }
        }
        guard formation == .cells else { return weight }
        if let share = cellsShareNow {
            if share > Self.cellsAim.upperBound { return 0 }
            if share < Self.cellsAim.lowerBound { weight *= Self.underCells }
        }
        return weight
    }

    /// Whether the look's stretch reaches its cap within `lead` seconds: the free looks' or
    /// the cells look's.
    func atCap(within lead: Float) -> Bool {
        (Formation.free.contains(formation) && freeStretch >= Self.longest - lead)
            || (formation == .cells && cellsStretch >= Self.cellsLongest - lead)
    }

    /// Whether a share is out of its aim in a way the look's change would mend, once the look
    /// has held `leastHold`: the free looks' above it in a free look or below it in another,
    /// the cells look's above it in the cells, or below it in a look that isn't free while
    /// the free looks have room. Never in a takeover, which ends on its own.
    var outOfAim: Bool {
        guard formation != .takeover, held >= Self.leastHold, let share = freeShare,
            let cellsShare = cellsShareNow
        else { return false }
        let isFree = Formation.free.contains(formation)
        if isFree ? share > Self.aim.upperBound : share < Self.aim.lowerBound { return true }
        if formation == .cells && cellsShare > Self.cellsAim.upperBound { return true }
        return !isFree && share < Self.aim.upperBound && cellsShare < Self.cellsAim.lowerBound
    }

    /// Whether the look is due to change, a stretch at its cap within `lead` seconds or a
    /// share out of its aim; never a takeover. At a track's `calm`, a calm look's share waits
    /// for its drift, which comes sooner for it and changes the formation.
    func isDue(within lead: Float, calm: Float) -> Bool {
        formation != .takeover && (atCap(within: lead) || (!Ambience.isCalm(calm) && outOfAim))
    }
}
