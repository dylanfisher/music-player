import Analysis

/// The stereo image as directed values (99w4, ADR 0320): a wide mix loosens the flock, and each
/// group of orbs leans toward the side its bands are panned to, so a hard-panned hat draws the
/// flock its way and its shocks land there. Both ease from the live analysis's pan and width,
/// fade in with the track, and are each scaled by a panel lever, 0 the old picture to the bit.
/// No voice: the orbs follow pan while nothing leads their place, the guard 99u2's lead voice
/// adds when the voice leads it.
struct StereoVisuals: Equatable, Sendable {
    /// The width most masters have, over which a wider mix loosens the flock.
    static let quietWidth: Float = 0.15
    /// The spread a width of 1 adds over `quietWidth`, at the lever's 1.
    static let spreadPerWidth: Float = 0.6
    /// How far an orb leans at a pan of 1, as a share of its path's radius.
    static let lean: Float = 0.35
    static let spreadSeconds: Float = 2
    static let panSeconds: Float = 0.5

    /// The spread the width adds, and each band group's lean, low first.
    private(set) var spread: Float = 0
    private(set) var pan = SIMD3<Float>.zero

    init() {}

    /// Eases toward `features`' image, scaled by `fade`, the track's start, and the levers.
    mutating func step(
        _ features: LiveFeatures, fade: Float, spreadLever: Float, orbLever: Float, dt: Float
    ) {
        let heard = features.isTapped ? fade : 0
        let wide = max(features.stereo.width - Self.quietWidth, 0) * Self.spreadPerWidth
        spread += (wide * heard * spreadLever - spread) * SongCues.share(dt, Self.spreadSeconds)
        pan += (features.stereo.pan * heard * orbLever - pan) * SongCues.share(dt, Self.panSeconds)
    }
}

extension Director {
    /// Steps the stereo image, puts its lean on `direction` and returns the spread it adds.
    /// Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepStereo(
        _ direction: inout Direction, features: LiveFeatures, base: TuningValues, fade: Float,
        dt: Float
    ) -> Float {
        stereo.step(
            features, fade: fade, spreadLever: base.float(.stereoSpread),
            orbLever: base.float(.stereoOrbs), dt: dt)
        direction.stereoPan = stereo.pan
        return stereo.spread
    }
}
