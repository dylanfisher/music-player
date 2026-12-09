import simd

/// A full 360° camera around the flock's center (ADR 0256): an orientation quaternion
/// built from independent azimuth and elevation angles so the camera passes over both poles
/// and underneath without gimbal lock or flipping its up vector.
struct FlockCamera: Equatable {
    var orientation: simd_quatf
    var distance: Float

    /// Camera at `azimuth` (yaw around world Y) and `elevation` (pitch around the camera's
    /// local X, positive rising over the top pole and continuing through ±π underneath).
    init(azimuth: Float, elevation: Float, distance: Float) {
        orientation = Self.orientation(azimuth: azimuth, elevation: elevation)
        self.distance = distance
    }

    init(orientation: simd_quatf, distance: Float) {
        self.orientation = simd_normalize(orientation)
        self.distance = distance
    }

    /// Quaternion for `azimuth` around world Y followed by `-elevation` around local X.
    static func orientation(azimuth: Float, elevation: Float) -> simd_quatf {
        simd_quatf(angle: azimuth, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: -elevation, axis: SIMD3(1, 0, 0))
    }

    /// Orthonormal camera basis in world space; `back` points from the center toward the eye.
    var right: SIMD3<Float> { orientation.act(SIMD3(1, 0, 0)) }
    var up: SIMD3<Float> { orientation.act(SIMD3(0, 1, 0)) }
    var back: SIMD3<Float> { orientation.act(SIMD3(0, 0, 1)) }
    var eye: SIMD3<Float> { back * distance }

    /// View matrix looking from `eye` at the origin using the carried basis.
    var viewMatrix: simd_float4x4 {
        let r = right
        let u = up
        let b = back
        let e = b * distance
        return simd_float4x4(
            SIMD4(r.x, u.x, b.x, 0), SIMD4(r.y, u.y, b.y, 0), SIMD4(r.z, u.z, b.z, 0),
            SIMD4(-simd_dot(r, e), -simd_dot(u, e), -simd_dot(b, e), 1))
    }

    /// View-projection matrix into Metal's clip space (depth 0 at `near` to 1 at `far`).
    func viewProjection(
        fieldOfView: Float, aspect: Float, near: Float = FlockRenderer.nearPlane, far: Float = 20
    ) -> simd_float4x4 {
        Self.perspective(fovY: fieldOfView, aspect: aspect, near: near, far: far) * viewMatrix
    }

    /// Metal's clip space: depth from 0 at `near` to 1 at `far`.
    static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fovY / 2)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(
            SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0))
    }
}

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
