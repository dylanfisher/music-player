import simd

extension FlockRenderer {
    /// A camera that circles the flock slowly, rising and falling a little, `angle` around;
    /// `above` of the way to looking down on it from over the top.
    static func camera(
        angle: Float, distance: Float, fieldOfView: Float, aspect: Float, above: Float = 0
    ) -> simd_float4x4 {
        let around = SIMD3<Float>(sin(angle), 0.3 * sin(angle * 0.7), cos(angle))
        // Not straight down, where the up direction would be undefined.
        let over = SIMD3<Float>(0.15 * sin(angle), 1, 0.15 * cos(angle))
        let eye = simd_normalize(around + (over - around) * above) * distance
        return perspective(fovY: fieldOfView, aspect: aspect, near: nearPlane, far: 20)
            * lookAt(eye: eye, up: SIMD3(0, 1, 0))
    }

    /// Metal's clip space: depth from 0 at `near` to 1 at `far`.
    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float)
        -> simd_float4x4
    {
        let y = 1 / tan(fovY / 2)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(
            SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0))
    }

    /// Looking from `eye` at the center.
    private static func lookAt(eye: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let back = simd_normalize(eye)
        let right = simd_normalize(simd_cross(up, back))
        let top = simd_cross(back, right)
        return simd_float4x4(
            SIMD4(right.x, top.x, back.x, 0), SIMD4(right.y, top.y, back.y, 0),
            SIMD4(right.z, top.z, back.z, 0),
            SIMD4(-simd_dot(right, eye), -simd_dot(top, eye), -simd_dot(back, eye), 1))
    }
}
