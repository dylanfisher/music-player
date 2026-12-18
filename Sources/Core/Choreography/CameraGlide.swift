import Foundation
import simd

/// The view's glide (ADR 0446): the rig's view follows the way its parts give through a
/// critically damped spring, so it turns with one smooth speed where the parts would turn it
/// in steps. Measured on nine of the corpus's hard tracks, half of the view's two-steps (two
/// peaks of its turning speed within 1.5 s, the owner's "two quick movements instead of one
/// fluid") came from the formation's framing (`CameraFraming.apply`): its pull toward a pole
/// fades out and back in across the taper band as a move carries the way over the shape's
/// equator, which turned a move of 0.8 rad/s at up to 5 rad/s in two humps. A third came from
/// moves that start as another comes to rest. Each part is continuous; their sum was not one
/// move. The spring takes the way they sum to, so a new target partway through a turn blends
/// from the view's way and speed.
struct CameraGlide: Equatable {
    /// The view's turning speed, an axis times radians a second, in world space.
    private(set) var turning = SIMD3<Float>.zero

    /// The way to show `dt` after `shown`, following `target` with a time constant of
    /// `seconds`: the closed form of a critically damped spring toward a target held over the
    /// step, so a long frame neither overshoots nor diverges. With no way shown yet the view
    /// takes `target` at rest.
    mutating func follow(
        _ target: simd_quatf, from shown: simd_quatf?, seconds: Float, dt: Float
    ) -> simd_quatf {
        guard let shown, seconds > 0 else {
            turning = .zero
            return target
        }
        // The turn from the way shown to the target, the shorter way, as an axis times an
        // angle: the spring's distance from its rest, negated.
        var gap = target * shown.inverse
        if gap.real < 0 { gap = simd_quatf(vector: -gap.vector) }
        let away = -Self.rotationVector(gap)
        let rate = 1 / seconds
        let decay = exp(-rate * dt)
        let pushed = (turning + rate * away) * dt
        turning = (turning - rate * pushed) * decay
        let step = (away + pushed) * decay - away
        return simd_normalize(Self.rotation(step) * shown)
    }

    /// Takes the way whole, at rest: a cut, or the glide off.
    mutating func stop() { turning = .zero }

    /// `q`'s rotation as an axis times its angle, `q` the shorter way (its real part not
    /// negative).
    static func rotationVector(_ q: simd_quatf) -> SIMD3<Float> {
        let sine = simd_length(q.imag)
        guard sine > 1e-9 else { return 2 * q.imag }
        return q.imag / sine * (2 * atan2(sine, q.real))
    }

    /// The rotation of `vector`'s length in radians about its direction.
    static func rotation(_ vector: SIMD3<Float>) -> simd_quatf {
        let angle = simd_length(vector)
        guard angle > 1e-9 else {
            let half = vector / 2
            return simd_normalize(simd_quatf(ix: half.x, iy: half.y, iz: half.z, r: 1))
        }
        return simd_quatf(angle: angle, axis: vector / angle)
    }
}
