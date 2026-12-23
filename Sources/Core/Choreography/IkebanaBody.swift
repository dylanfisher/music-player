import simd

/// What a composition does to the flock's own motion, so its body has edges and holes on any
/// music (ADR 0528).
extension Ikebana {
    /// On music that isn't calm: what the flock's pace and its noise are multiplied by, and
    /// where its settling density, its separation and its spread go. The noise did the most: it
    /// threw the particles across the grown edge faster than the edge turned them back, so the
    /// body was one soft lump. The last three are near a calm haze's, whose banks hold a shape.
    static let pace: Float = 0.3
    static let noise: Float = 0.1
    static let settle: Float = 2.8
    static let separation: Float = 0.4
    static let spread: Float = 0.6

    /// Slows, quiets and gathers the flock by `share`, 0 to 1: the pace the way Slow Body does,
    /// so the particles a hit moves get the cut back (`BodyPace.given`).
    func gather(_ direction: inout Direction, by share: Float) {
        guard share > 0 else { return }
        let motion = 1 + (Self.pace - 1) * share
        let given = BodyPace.given(motion)
        direction.topSpeed /= 1 + given.x
        direction.forceScale /= 1 + given.y
        direction.accentPace = (1 + direction.accentPace) * (1 + given) - 1
        direction.scaleNoise(1 + (Self.noise - 1) * share)
        direction.ambience.settle += (Self.settle - direction.ambience.settle) * share
        direction.ambience.separation +=
            (Self.separation - direction.ambience.separation) * share
        direction.spread += max(Self.spread - direction.spread, 0) * share
    }
}
