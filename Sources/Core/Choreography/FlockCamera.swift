import simd

/// A full 360° camera around the flock's center (ADR 0256): an orientation quaternion
/// built from independent azimuth and elevation angles so the camera passes over both poles
/// and underneath without gimbal lock or flipping its up vector.
package struct FlockCamera: Equatable {
    /// The camera's near plane, in world units from the eye.
    package static let nearPlane: Float = 0.1

    package var orientation: simd_quatf
    package var distance: Float
    /// The point the camera looks at, the flock's center by default (ADR 0315).
    var target = SIMD3<Float>.zero
    /// The camera's turn about its line of sight, in radians, counterclockwise as seen from
    /// the eye: the picture turns the other way.
    var roll: Float = 0

    /// Camera at `azimuth` (yaw around world Y) and `elevation` (pitch around the camera's
    /// local X, positive rising over the top pole and continuing through ±π underneath).
    package init(azimuth: Float, elevation: Float, distance: Float) {
        orientation = Self.orientation(azimuth: azimuth, elevation: elevation)
        self.distance = distance
    }

    package init(orientation: simd_quatf, distance: Float) {
        self.orientation = simd_normalize(orientation)
        self.distance = distance
    }

    /// Quaternion for `azimuth` around world Y followed by `-elevation` around local X.
    package static func orientation(azimuth: Float, elevation: Float) -> simd_quatf {
        simd_quatf(angle: azimuth, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: -elevation, axis: SIMD3(1, 0, 0))
    }

    /// Orthonormal camera basis in world space; `back` points from the center toward the eye.
    /// The roll turns `right` and `up` about `back`; at 0 they are the orientation's own.
    package var right: SIMD3<Float> {
        let right = orientation.act(SIMD3(1, 0, 0))
        guard roll != 0 else { return right }
        return cos(roll) * right + sin(roll) * orientation.act(SIMD3(0, 1, 0))
    }
    package var up: SIMD3<Float> {
        let up = orientation.act(SIMD3(0, 1, 0))
        guard roll != 0 else { return up }
        return cos(roll) * up - sin(roll) * orientation.act(SIMD3(1, 0, 0))
    }
    package var back: SIMD3<Float> { orientation.act(SIMD3(0, 0, 1)) }
    /// Its right, up and back as columns: what takes a place on the frame to the flock's space.
    package var facing: simd_float3x3 { simd_float3x3(right, up, back) }
    package var eye: SIMD3<Float> { target == .zero ? back * distance : target + back * distance }

    /// View matrix looking from `eye` at `target` using the carried basis.
    var viewMatrix: simd_float4x4 {
        let r = right
        let u = up
        let b = back
        let e = eye
        return simd_float4x4(
            SIMD4(r.x, u.x, b.x, 0), SIMD4(r.y, u.y, b.y, 0), SIMD4(r.z, u.z, b.z, 0),
            SIMD4(-simd_dot(r, e), -simd_dot(u, e), -simd_dot(b, e), 1))
    }

    /// View-projection matrix into Metal's clip space (depth 0 at `near` to 1 at `far`).
    package func viewProjection(
        fieldOfView: Float, aspect: Float, near: Float = nearPlane, far: Float = 20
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

/// The orbit's elevation eased `above` of the way to looking down from over the top (a look's
/// `above`, ADR 0256). From any elevation there are two ways to the top, and the shorter one
/// changes sides when the camera passes straight under the flock; picking it each frame would
/// snap the camera by a turn's share mid-ease. So the way is picked while `above` is 0 and kept
/// until it is 0 again. The orbit's elevation may wrap at ±π: it is unwrapped against the last.
struct OverheadView {
    /// Below this `above`, the way to the top is picked again: a pick that changes moves the
    /// camera by at most 2π times this.
    static let picking: Float = 1e-3
    private var top: Float = .pi / 2
    private var last: Float?

    init() {}

    mutating func elevation(base wrapped: Float, above: Float) -> Float {
        var base = wrapped
        if let last { base += 2 * .pi * ((last - base) / (2 * .pi)).rounded() }
        last = base
        if above < Self.picking {
            top = .pi / 2 + 2 * .pi * ((base - .pi / 2) / (2 * .pi)).rounded()
        }
        return base + (top - base) * above
    }
}
