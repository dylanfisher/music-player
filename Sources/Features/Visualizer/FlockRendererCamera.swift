import Choreography
import simd

extension FlockRenderer {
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
