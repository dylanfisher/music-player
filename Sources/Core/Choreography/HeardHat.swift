import Analysis

/// Whether a hat sounded this step, as the drums tracker hears it (ADR 0326): the one source
/// the hat's sparkle answers. Only a hat the tracker is sure of counts, read once, and only
/// `gapSeconds` after the last that counted (ADR 0403).
struct HeardHat {
    /// A hat within this of the last that counted starts no sparkle: hats on the sixteenths lit
    /// a new share of the flock up to eleven times a second, which read as flicker. Longer than
    /// the tracker's own wait, so a frame that reads the same hit again is within it too, and
    /// longer than a sparkle's light lasts (`HatSparkle`), so the renderer never drops one.
    static let gapSeconds: Float = 0.4
    /// The share of a sparkle's light a track that is not hard keeps; a hard one keeps it whole
    /// (ADR 0403), so a loud track that is not hard sparkles little. The jolt keeps its size.
    static let softShare: Float = 0.25

    private var sinceHat = Float.infinity

    /// The share of a sparkle's light at `hardCut`, 0 for a track not hard to 1 for a hard one
    /// (`LookDirector.hardCuts`).
    static func share(hardCut: Float) -> Float {
        softShare + (1 - softShare) * min(max(hardCut, 0), 1)
    }

    /// Whether `drums` holds a new hat that counts.
    mutating func step(drums: DrumReading, dt: Float) -> Bool {
        if dt > 0 { sinceHat += dt }
        guard drums.hat > 0, drums.hatConfidence >= DrumReading.heard,
            sinceHat >= Self.gapSeconds
        else { return false }
        sinceHat = 0
        return true
    }
}
