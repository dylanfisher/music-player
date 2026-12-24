import simd

/// The slow trails' color-shifting fade (ADR 0258): each channel fades on its own clock, so
/// an aging trail doesn't go gray. Warm music's trails cool into embers, red outliving
/// green and blue; cool music's into deep blue or violet, blue outliving red and green. A track's scheme gives its own two ends (ADR 0567).
/// A channel's time is the trails' fade time times its scale, and its keep over a step
/// `exp(-dt / time)`, so a second of trail fades the same at any frame rate.
package enum TrailCooling {
    /// How the channels' times differ at full amount, before the longest is scaled to 1.
    static let embers = SIMD3<Float>(0.8, 0, -0.75)
    static let violet = SIMD3<Float>(-0.5, -0.7, 0.8)
    /// The least a channel's time is, as a share of the fade time.
    package static let least: Float = 0.15

    /// How the channels' times differ for a trail that cools into `color`: the ones it has more of
    /// last.
    package static func cooling(into color: SIMD3<Float>) -> SIMD3<Float> {
        1.5 * (color / max(color.max(), 1e-4) - 0.5)
    }

    /// Each channel's fade time as a multiple of the trails', for `amount` 0 to 1 of the
    /// shift and music `warmth`, 0 (cool) to 1 (warm). The channel that lasts keeps the
    /// trails' own time, scale 1, so the shift only has the others cool sooner: the light
    /// ceiling's operating point and the track-change flush are the panel's whatever the shift.
    package static func scales(
        amount: Float, warmth: Float, cool violet: SIMD3<Float> = violet,
        warm embers: SIMD3<Float> = embers
    ) -> SIMD3<Float> {
        let share = min(max(warmth, 0), 1)
        let shift = (violet + (embers - violet) * share) * min(max(amount, 0), 1)
        let raw = SIMD3<Float>(repeating: 1) + shift
        return simd_max(raw / raw.max(), SIMD3(repeating: least))
    }

    /// What each channel of the trails, and the dark trails' darkness, keeps over `dt`
    /// seconds when the trails fade over `seconds`.
    package static func keeps(dt: Float, seconds: Float, scales: SIMD3<Float>) -> SIMD4<Float> {
        let times = seconds * scales
        return SIMD4(
            exp(-dt / times.x), exp(-dt / times.y), exp(-dt / times.z), exp(-dt / seconds))
    }
}
