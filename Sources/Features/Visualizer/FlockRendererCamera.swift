import Choreography
import simd

extension FlockRenderer {
    /// The kick's thump, `thump` times the `kick` weight and the low orb's `beat`, held to
    /// what keeps the farthest particle it pushes out in front of the near plane for a camera
    /// at `distance`, which an eye on its circle is never nearer than.
    static func thumpShare(thump: Float, kick: Float, beat: Float, distance: Float) -> Float {
        let room = (distance - FlockCamera.nearPlane) / (particleReach * sphereRadius) - 1
        return min(thump * kick * beat, max(room, 0))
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
