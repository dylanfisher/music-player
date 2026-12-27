import Foundation
import simd

/// The framing's care for the flocks beside the body (ADR 0643): one that would be cut by the frame's edge
/// has the view shift a little its way and stand a little further back, and one so near the eye that it would
/// take the frame has it stand back. By how far each stands out (`FlockPlaces`) and how much of it is off
/// the frame, so two on opposite sides ask for distance alone, and one well inside for nothing.
///
/// What it asks for is worked out for the view without it, so it never chases its own shift. It follows on
/// slow springs and is small: the body stays the main thing. Those far off the frame are left there.
struct CameraFlocks {
    /// The most the view shifts, in the flock's reaches, and the furthest back it stands.
    static let mostShift: Float = 0.4
    static let mostBack: Float = 0.24
    /// The frame a flock is kept in, in frame halves, and how far past it one is left where it is.
    static let edge: Float = 0.92
    static let past: ClosedRange<Float> = 0.35...1.1
    /// How much of what is off the frame the shift takes; the rest is the distance's.
    static let shifts: Float = 0.7
    /// The share of the frame's half height one may take before the view stands back from it.
    static let large: Float = 0.6
    /// And from which on the view doesn't shift to bring it in: so near the eye it would fill the frame.
    static let filling: ClosedRange<Float> = 0.6...1.1
    /// How far before the eye one is seen at all.
    static let ahead: ClosedRange<Float> = 0.15...0.6

    /// What the point looked at is moved by, and what the distance is multiplied by.
    private(set) var point = SIMD3<Float>.zero
    private(set) var back: Float = 1
    private var glides = [Glide](repeating: Glide(), count: 4)
    /// Where the body's own place put the frame last.
    var aim = SIMD2<Float>.zero

    /// The shift asked for, right and up in the world, and how much further back, in shares, by `camera`
    /// without either.
    static func asked(
        _ places: [FlockPlaces.Place], camera: FlockCamera, fieldOfView: Float, aspect: Float,
        aim: SIMD2<Float>, reach: Float
    ) -> (shift: SIMD2<Float>, back: Float) {
        let tangent = tan(fieldOfView / 2)
        var (shift, back, all) = (SIMD2<Float>.zero, Float(0), Float(0))
        for place in places {
            let off = place.at - camera.target
            let depth = camera.distance - simd_dot(off, camera.back)
            let weight = place.sight * TrackCharacter.smooth(depth, ahead)
            guard weight > 0 else { continue }
            all += weight
            let half = SIMD2(aspect, 1) * tangent * depth
            let middle = SIMD2(simd_dot(off, camera.right), simd_dot(off, camera.up)) / half + aim
            let wide = SIMD2<Float>(repeating: place.wide) / half
            var over = SIMD2<Float>.zero
            for axis in 0..<2 {
                let out = max(abs(middle[axis]) + wide[axis] - edge, 0)
                // One wider than the frame can't be kept in it.
                let kept = min(out, 1) * (1 - TrackCharacter.smooth(abs(middle[axis]) - edge, past))
                over[axis] = middle[axis] < 0 ? -kept : kept
            }
            let size = place.wide / (tangent * depth)
            shift += weight * shifts * (1 - TrackCharacter.smooth(size, filling)) * over * half
            let further = max(abs(over.x), abs(over.y)) * (1 - shifts) + max(size - large, 0)
            back += weight * further * depth / max(camera.distance, 1e-3)
        }
        // Many ask for more than one does, but not each for as much.
        let shared = 1 / max(all, 1).squareRoot()
        (shift, back) = (shared * shift, shared * back)
        let most = mostShift * reach
        let length = simd_length(shift)
        // Eased into its most, so one more flock out there is no jump.
        if length > 0 { shift *= most * tanh(length / most) / length }
        return (shift, mostBack * tanh(back / mostBack))
    }

    /// Follows the flocks of `inputs` as `camera`, whose target and distance are without this, sees them;
    /// `open`, 0 to 1, is how far the camera is outside the flock and its own.
    mutating func step(_ inputs: CameraRig.Inputs, open: Float, camera: FlockCamera) {
        let share = open * inputs.move.subject.flocks
        guard inputs.dt > 0, share > 0 || back != 1 || point != .zero else { return }
        var aims = SIMD4<Float>.zero
        if share > 0, !inputs.flocks.places.isEmpty {
            let asked = Self.asked(
                inputs.flocks.places, camera: camera, fieldOfView: inputs.fieldOfView,
                aspect: min(inputs.aspect, CameraRig.broadest), aim: aim,
                reach: inputs.floor.reach ?? FlockSpace.sphereRadius)
            let to = share * (asked.shift.x * camera.right + asked.shift.y * camera.up)
            aims = SIMD4(to, share * asked.back)
        }
        for index in 0..<4 {
            glides[index].step(to: aims[index], over: CameraLook.calmSeconds, dt: inputs.dt)
        }
        point = SIMD3(glides[0].value, glides[1].value, glides[2].value)
        back = 1 + max(glides[3].value, 0)
        // Home again, to the bit.
        if share == 0, simd_length(point) < 1e-4, back < 1 + 1e-4 { self = CameraFlocks() }
    }
}
