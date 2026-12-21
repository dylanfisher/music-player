import simd

/// The aim's slow wander inside the form (plan entry 4p, ADR 0315's amendment of 2026-12-21).
/// The owner, round 9, Lover's Acid 5:01: "the looking around from inside that was happening a
/// few seconds before this was nice ... encourage that a bit more". The look round from inside
/// (`CameraExplore`) turns the eye about the center, so it always looks at the center. While it
/// is in, the aim also wanders, about the eye, the eye staying where the turn put it: across
/// and up on two slow waves each, so the view looks round the form rather than at its middle.
/// Its size follows the look round's share, so it eases in and out with the shot, and it
/// answers no hit.
enum InsideLook {
    /// The most the aim turns from the center, across and up, in radians, all the way in.
    static let reach = SIMD2<Float>(0.45, 0.2)
    /// The waves' periods in seconds, two across and two up, apart so the path doesn't soon
    /// repeat; with `reach` the aim turns under 0.08 rad a second.
    static let periods = SIMD4<Float>(31, 53, 41, 67)
    static let phases = SIMD4<Float>(0, 1.3, 0.7, 2.1)

    /// The aim's turn across and up at `clock` seconds of the look round, at `share` of the
    /// way in.
    static func angles(clock: Float, share: Float) -> SIMD2<Float> {
        let s = SIMD4(
            sin(2 * .pi * clock / periods.x + phases.x),
            sin(2 * .pi * clock / periods.y + phases.y),
            sin(2 * .pi * clock / periods.z + phases.z),
            sin(2 * .pi * clock / periods.w + phases.w))
        return reach * SIMD2(0.6 * s.x + 0.4 * s.y, 0.6 * s.z + 0.4 * s.w) * share
    }

    /// The turn of the camera's way for `angles`: across about its up, then up about its right.
    static func turn(_ angles: SIMD2<Float>) -> simd_quatf {
        simd_quatf(angle: angles.x, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: angles.y, axis: SIMD3(1, 0, 0))
    }
}
