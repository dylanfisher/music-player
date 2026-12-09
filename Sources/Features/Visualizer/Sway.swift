import simd

/// The whole picture's sway (ADR 0253), applied by the last pass to the composed frame: the
/// trails live in screen space, so moving the camera would leave them behind, and moving
/// what they hold would resample them every frame and blur their lines.
extension FlockRenderer {
    /// The last pass's `FlockUniforms.sway` for `sway`, an `Ambience.Frame.sway`, on a `width`
    /// by `height` target: the turn and drift, zoomed in just enough that every pixel shown
    /// comes from inside the frame drawn, and the breath on top.
    static func swayUniform(_ sway: SIMD4<Float>, width: Int, height: Int) -> SIMD4<Float> {
        guard sway != .zero else { return SIMD4(1, 0, 0, 0) }
        let half = SIMD2(Float(width), Float(height)) / 2
        let shift = SIMD2(sway.x, sway.y) * half
        let (c, s) = (cos(sway.z), abs(sin(sway.z)))
        let fit = max(
            (half.x * c + half.y * s) / (half.x - abs(shift.x)),
            (half.y * c + half.x * s) / (half.y - abs(shift.y)))
        let zoom = max(fit, 1) * (1 + sway.w)
        return SIMD4(cos(sway.z) / zoom, sin(sway.z) / zoom, shift.x, shift.y)
    }
}
