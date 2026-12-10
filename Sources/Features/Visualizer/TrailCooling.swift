import simd

/// The slow trails' color-shifting fade (ADR 0258): each channel fades on its own clock, so
/// an aging trail doesn't go gray. Warm music's trails cool into embers, red outliving
/// green and blue; cool music's into deep blue or violet, blue outliving red and green.
/// A channel's time is the trails' fade time times its scale, and its keep over a step
/// `exp(-dt / time)`, so a second of trail fades the same at any frame rate.
enum TrailCooling {
    /// How much longer than the fade time the channel that lasts keeps its light, and how much
    /// shorter the others take, at full amount.
    static let embers = SIMD3<Float>(0.8, 0, -0.75)
    static let violet = SIMD3<Float>(-0.5, -0.7, 0.8)
    /// The least a channel's time is, as a share of the fade time.
    static let least: Float = 0.15

    /// Each channel's fade time as a multiple of the trails', for `amount` 0 to 1 of the
    /// shift and music `warmth`, 0 (cool) to 1 (warm).
    static func scales(amount: Float, warmth: Float) -> SIMD3<Float> {
        let share = min(max(warmth, 0), 1)
        let shift = (violet + (embers - violet) * share) * min(max(amount, 0), 1)
        return simd_max(SIMD3(repeating: 1) + shift, SIMD3(repeating: least))
    }

    /// What each channel of the trails, and the dark trails' darkness, keeps over `dt`
    /// seconds when the trails fade over `seconds`.
    static func keeps(dt: Float, seconds: Float, scales: SIMD3<Float>) -> SIMD4<Float> {
        let times = seconds * scales
        return SIMD4(
            exp(-dt / times.x), exp(-dt / times.y), exp(-dt / times.z), exp(-dt / seconds))
    }
}
