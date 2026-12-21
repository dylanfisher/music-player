/// Flock Order (plan entry 6, ADR 0469): puts the flock at its transition between an ordered
/// stream and a boil, where Local Order decides which side a patch falls on, so bodies form,
/// merge and split in places. At the panel's alignment no noise is low enough for the flock to
/// order, so the lever first raises the alignment toward `alignment`, then sets the noise to
/// `FlockTransition`'s for it, times the mood's share of the transition's noise.
package enum FlockOrder {
    /// The alignment the lever raises the steer pass's to at 1, before the mood's multiplier:
    /// the least measured alignment with a transition well clear of no noise.
    static let alignment: Float = 8
    /// The mood's share of the transition's noise the lever lets through: a build's 0.15 at six
    /// times the alignment locks the flock into one stream, and a breakdown's 2.5 boils it.
    static let shares: ClosedRange<Float> = 0.6...1.6

    /// The steer pass's alignment and noise at `lever`, from the panel's and director's
    /// `alignment` (before the mood's `multiplier`) and `noise`; the mood's `share` of the
    /// transition's noise, 1 at it. A noise of 0 stays 0, so the panel's 0 still turns it off.
    /// The lever gives way by the part's `foam` share (ADR 0470's amendment): in a busy main
    /// part the transition's lower noise and the raised alignment rebuild the cell-wall foam
    /// the swarm's noise broke. At 0 it is as before.
    package static func lifted(
        alignment: Float, multiplier: Float, noise: Float, share: Float, lever: Float,
        particles: Int, flow: Float, foam: Float = 0
    ) -> (alignment: Float, noise: Float) {
        guard lever > 0 else { return (alignment, noise) }
        let lever = lever * (1 - foam)
        let raised = alignment + lever * max(Self.alignment - alignment, 0)
        guard noise > 0 else { return (raised, noise) }
        let edge = FlockTransition.noise(
            alignment: raised * max(multiplier, 0), particles: particles, flow: flow)
        let aim = edge * min(max(share, shares.lowerBound), shares.upperBound)
        return (raised, noise + lever * (aim - noise))
    }

    /// Local Order as the director gives it: the panel's moved `lever` of the way to the
    /// mood's `directed` value, so at 0 it is the panel's.
    static func localOrder(panel: Float, directed: Float, lever: Float) -> Float {
        guard lever > 0 else { return panel }
        return min(max(panel + lever * (directed - panel), -2), 2)
    }

    /// The mood's Local Order, -1 to 1, before the track's character scales it: a build under
    /// 0, so streams lock before the drop; a breakdown and a calm part over 0, so ordered
    /// patches loosen and loose ones gather; a drop near 0. A first table, to be judged.
    static func localOrder(_ mood: SwarmPhysics.Mood) -> Float {
        switch mood {
        case .build: -1
        case .drop: 0
        case .main: 0.3
        case .breakdown: 0.8
        case .calm: 1
        }
    }

    /// `unit` in Local Order's own range by the track's character: a hard track locks its
    /// streams harder under 0, to -2, and a calm one loosens them more over it, to 2.
    static func localOrder(unit: Float, hardness: Float, calm: Float) -> Float {
        unit < 0
            ? unit * (1 + min(max(hardness, 0), 1)) : unit * (1 + min(max(calm, 0), 1))
    }
}
