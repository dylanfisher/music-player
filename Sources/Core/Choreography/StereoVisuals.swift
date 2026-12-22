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
    /// What a mix opening wide adds to the spread, at the lever's 1, over what its width does,
    /// and gives back as the new width becomes the usual one (ADR 0506).
    static let wideningSpread: Float = 0.2
    /// How many times faster than a sweep turns a lean follows it: at the pan's own ease a
    /// sweep of one a second would keep a third of its swing.
    static let sweepFollow: Float = 4

    /// The spread the width adds, and each band group's lean, low first.
    private(set) var spread: Float = 0
    private(set) var pan = SIMD3<Float>.zero
    /// The image the sides' force reads (ADR 0322), scaled by its lever: xyz each band
    /// group's pan, eased as `pan`, w the width over `quietWidth`, eased as `spread`.
    private(set) var sides = SIMD4<Float>.zero
    /// The image shown in light, colour and the hits' sides (ADR 0444).
    var show = StereoShow()

    init() {}

    /// Eases toward `features`' image, scaled by `fade`, the track's start, and the levers.
    mutating func step(
        _ features: LiveFeatures, fade: Float, spreadLever: Float, orbLever: Float,
        sidesLever: Float, dt: Float
    ) {
        let heard = features.isTapped ? fade : 0
        let wide =
            max(features.stereo.width - Self.quietWidth, 0) * Self.spreadPerWidth
            + features.stereo.widening * Self.wideningSpread
        spread += (wide * heard * spreadLever - spread) * SongCues.share(dt, Self.spreadSeconds)
        let follow = Self.follow(features.stereo, seconds: Self.panSeconds, dt: dt)
        pan += (features.stereo.pan * heard * orbLever - pan) * follow
        let image =
            SIMD4(features.stereo.pan, max(features.stereo.width - Self.quietWidth, 0)) * heard
            * sidesLever
        sides +=
            (image - sides)
            * SIMD4(follow, SongCues.share(dt, Self.spreadSeconds))
    }

    /// The share of the way each band group's pan is followed in `dt`, over `seconds`, or as
    /// far as the group sweeps (`PanSweep`) fast enough to keep the sweep's swing.
    static func follow(_ stereo: StereoFeatures, seconds: Float, dt: Float) -> SIMD3<Float> {
        func share(_ sweep: PanMotion) -> Float {
            guard sweep.confidence > 0 else { return SongCues.share(dt, seconds) }
            let swept = min(seconds, 1 / (2 * .pi * sweep.rateHz * sweepFollow))
            return SongCues.share(dt, seconds + (swept - seconds) * sweep.confidence)
        }
        return SIMD3(
            SongCues.share(dt, seconds), share(stereo.midSweep), share(stereo.highSweep))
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
            orbLever: base.float(.stereoOrbs), sidesLever: base.float(.stereoSides), dt: dt)
        direction.stereoPan = stereo.pan
        direction.stereoSides = stereo.sides
        stereo.show.step(
            features, fade: fade, lightLever: base.float(.stereoLight),
            toneLever: base.float(.stereoTone), hitsLever: base.float(.stereoHits), dt: dt)
        direction.stereoLight = SIMD4(lowHalf: stereo.show.light, highHalf: stereo.show.hitSides)
        direction.stereoTone = stereo.show.tone
        return stereo.spread
    }
}
