import Choreography

/// The sphere's hold gives near the clump line, as the rings' pull does (`ringsGive`).
///
/// A sphere is a thin shell, so the director counts none of a shape's occupancy as a clump
/// (`Director`'s clump line falls to 0 under a full shape), and nothing spreads the flock back
/// once the hold has packed it onto the shell. Under hard music the hold alone, at the
/// formation pull's default, packed it to 0.02 to 0.05 of the cells for up to 16 s, whichever
/// orbs were drawn (ADR 0435).
extension FlockRenderer {
    /// What the shapes' pull is multiplied by: 1 away from the clump line, falling to
    /// `ringsLeast` as the occupancy falls to it, by the share of the sphere in the shape. Both
    /// weights scale alike, since their ratio splits the particles between the two shapes.
    static func sphereGive(_ shapes: ShapeMix, occupancy: Float?, clumped: Float) -> Float {
        let total = shapes.weights.sum()
        guard total > 0 else { return 1 }
        let sphere = [shapes.first, shapes.second].filter { $0.kind == .sphere }
            .reduce(0) { $0 + $1.weight }
        return ringsGive(occupancy: occupancy, clumped: clumped, rings: sphere / total)
    }
}
