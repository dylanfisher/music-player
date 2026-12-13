import Choreography
import simd

extension FlockRenderer {
    /// `viewProjection` with the flock's center moved `aim` across the frame, in frame halves,
    /// x to the right and y up (`FormBody`): a shift of the whole picture after the
    /// projection, so every particle and orb moves alike and depths are unchanged.
    static func aimed(_ viewProjection: simd_float4x4, at aim: SIMD2<Float>) -> simd_float4x4 {
        guard aim != .zero else { return viewProjection }
        var shift = matrix_identity_float4x4
        shift.columns.3 = SIMD4(aim.x, aim.y, 0, 1)
        return shift * viewProjection
    }

    /// A camera that circles the flock slowly, rising and falling a little, `angle` around;
    /// `above` of the way to looking down on it from over the top.
    static func camera(
        angle: Float, distance: Float, fieldOfView: Float, aspect: Float, above: Float = 0
    ) -> simd_float4x4 {
        let bob: Float = 0.29 * sin(angle * 0.7)
        let elevation = bob + (Float.pi / 2 - bob) * above
        return camera(
            azimuth: angle, elevation: elevation, distance: distance,
            fieldOfView: fieldOfView, aspect: aspect)
    }

    /// Full 360° camera at `azimuth` and `elevation` (radians), looking at the center from
    /// `distance`.
    static func camera(
        azimuth: Float, elevation: Float, distance: Float, fieldOfView: Float, aspect: Float
    ) -> simd_float4x4 {
        FlockCamera(azimuth: azimuth, elevation: elevation, distance: distance)
            .viewProjection(fieldOfView: fieldOfView, aspect: aspect)
    }
}

extension FlockRenderer {
    /// The orbit's elevation, which a test sets to look at a shape from a set height: the
    /// view goes there at once.
    var cameraElevation: Float {
        get { rig.orbitElevation }
        set { (rig.orbitElevation, rig.shown) = (newValue, nil) }
    }
}
