/// A track's first look (99v0b), apart so the director's step stays short: it waits a moment
/// for the track's map, so a track mapped before starts from what its map knows, not from the
/// tags and a neutral guess (ADR 0300).
extension Director {
    /// How long the first look waits for the map: a stored map comes in a few frames, a
    /// track mapped on the spot in seconds, which the first look doesn't wait for.
    static let openingWaitSeconds: Float = 0.5

    /// Whether the track's first look is due this step: once the director plans from a map,
    /// or `openingWaitSeconds` into the track without one. A map in time is the character at
    /// once, measured, so the first look is picked from it.
    @inline(never) mutating func openingDue(planning: Bool) -> Bool {
        guard pendingTrackLook else { return false }
        if planning, let plan {
            character.take(mapped: plan.traits)
            note("character from the map at once: \(character.traits.description)")
            return true
        }
        return trackSeconds >= Self.openingWaitSeconds
    }
}
