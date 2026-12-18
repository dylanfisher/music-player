import Foundation

/// A flock that holds itself (item 27, slice 2): the bound's sphere gives way to the flock's
/// own pull, so its outline is what it settles into. A particle on the flock's outskirts, where
/// it is thinner than it settles at, is drawn up the density's slope as the flock looks from
/// `range` away: toward the nearest body of particles, not toward the centre, so lobes, arms
/// and split parts each hold their own. Close in the flock's separation already pushes apart
/// where it is denser than it settles at. The grid's edge, which stops a lost particle and
/// brings it back dark, stays; so does the centering pull, which keeps the whole flock framed.
package enum SelfHold {
    /// What the renderer reads on a step.
    package struct Frame: Equatable, Sendable {
        /// How much the flock holds itself: 0 the bound as before; 1 no bound but the guard.
        package var share: Float = 0
        /// How far around a particle the flock sees itself, in the sphere's radii.
        package var range: Float = 0

        package static let none = Frame()
    }

    /// The range on the calmest music, and on the fastest, times Hold Range's: a calm body
    /// sees itself from further and holds as one; a fast one sees its near parts and splits.
    static let calmRange: Float = 1.25
    static let fastRange: Float = 0.75

    /// The frame at Self-held `lever` and Hold Range `range` on music of `pace`, 0 to 1,
    /// given way by `held`, the share a takeover, a macro-event or a field holds the flock to
    /// its shape, whose pulls the bound has held until now.
    static func frame(lever: Float, range: Float, pace: Float, held: Float) -> Frame {
        let share = min(max(lever, 0), 1) * (1 - min(max(held, 0), 1))
        guard share > 0 else { return .none }
        let pace = min(max(pace, 0), 1)
        return Frame(share: share, range: range * (calmRange + (fastRange - calmRange) * pace))
    }
}

extension Director {
    /// The flock's hold on `direction`, from the panel's Self-held and Hold Range and the shown
    /// music's pace. Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepSelfHold(_ direction: inout Direction, base: TuningValues) {
        direction.selfHold = SelfHold.frame(
            lever: base.float(.selfHeld), range: base.float(.holdRange), pace: shown.pace,
            held: heldShare(direction))
    }
}
