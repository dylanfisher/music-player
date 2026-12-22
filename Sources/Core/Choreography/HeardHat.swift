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
    /// The share of its size a sparkle keeps where the hats are at the track's sparsest, whole
    /// where they are at its busiest (ADR 0504); and the bars the course's scale eases over.
    static let sparseShare: Float = 0.35
    static let courseBars: Float = 1

    private var sinceHat = Float.infinity
    /// The hats' rate against the map's course of it.
    private(set) var scale = CourseScale()

    /// Eases the scale toward the map's `course` of the hats, none without one, and returns
    /// the share of its size a sparkle keeps at the rate `accents` hears: whole at the track's
    /// busiest, `sparseShare` at its sparsest, and whole with no course.
    mutating func size(_ accents: AccentFeatures, course: Course?, bar: Float, dt: Float) -> Float {
        scale.step(course?.range, ease: SongCues.share(dt, Self.courseBars * bar))
        let busy = scale.against(accents.hatShare)
        return scale.mixed(1, Self.sparseShare + (1 - Self.sparseShare) * busy)
    }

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
