import Analysis

/// Whether a hat sounded this step, as the drums tracker hears it (ADR 0326): the one source
/// the hat's sparkle answers. Only a hat the tracker is sure of counts, read once.
struct HeardHat {
    /// A hat within this of the last is the same one read again: the tracker's own wait.
    static let refractorySeconds = Float(DrumTracker.refractorySeconds)

    private var sinceHat = Float.infinity

    /// Whether `drums` holds a new hat.
    mutating func step(drums: DrumReading, dt: Float) -> Bool {
        if dt > 0 { sinceHat += dt }
        guard drums.hat > 0, drums.hatConfidence >= DrumReading.heard,
            sinceHat >= Self.refractorySeconds
        else { return false }
        sinceHat = 0
        return true
    }
}
