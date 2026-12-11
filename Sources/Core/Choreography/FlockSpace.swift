import simd

/// The flock's world, as the director's side places things in it and the renderer draws it.
package enum FlockSpace {
    /// The grid spans this far from the center each way; the sphere the flock is pulled back
    /// into sits inside it with room to overshoot.
    package static let gridHalfWidth: Float = 1.6
    /// The radius of the sphere the flock is pulled back into.
    package static let sphereRadius: Float = 1

    /// The formations' axis for the shader, which takes it as unit length: `axis` normalized,
    /// or straight up for one too short to have a direction, which would make them NaN.
    package static func formationAxis(_ axis: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(axis)
        return length > 1e-6 ? axis / length : SIMD3(0, 1, 0)
    }
}
