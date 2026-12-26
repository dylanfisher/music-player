import Foundation
import simd

/// A turn laid over the camera's finished way, as the rare moves' is (`CameraRare`), and a share of its
/// distance (plan entry 26, ADR 0633). The rig's own way comes to a move through its glide and the
/// formation's framing, which would smear a small jump and pull a quick turn back to the shape's views.
/// Laid over it, both show as they are, about the point the camera looks at.
///
/// It turns about the camera's own right and up, so it crosses no pole and never rolls the picture. It
/// stays where it was left. A cut composes its own view and takes it away whole; any other move carries
/// it home as it goes.
struct CameraLaid {
    /// What the rig takes each frame.
    struct Frame: Equatable, Sendable, CustomStringConvertible {
        var turn = CameraRare.level
        /// What the distance is multiplied by.
        var near: Float = 1

        init() {}

        var isLevel: Bool { near == 1 && turn == CameraRare.level }
        var description: String { isLevel ? "not turned" : "\(turn.vector) near \(near)" }
    }

    /// The nearest and the farthest it takes the camera.
    static let nears: ClosedRange<Float> = 0.86...1.12
    /// The fastest it goes home, in radians a second, and the least time of that glide.
    static let homePace: Float = 0.7
    static let homeSeconds: Float = 0.6

    private(set) var frame = Frame()
    /// Whether it is on its way home, and the glide there.
    private(set) var goesHome = false
    private var glide = CameraGlide()
    private var nearing = Glide()
    private var seconds: Float = homeSeconds

    /// Turns the eye by `angles`, to the camera's right and up in radians, and takes its distance
    /// `near` times as far.
    mutating func move(by angles: SIMD2<Float>, near: Float = 1) {
        let turned = CameraGlide.rotation(SIMD3(-angles.y, angles.x, 0))
        frame.turn = simd_normalize(frame.turn * turned)
        frame.near = min(max(frame.near * near, Self.nears.lowerBound), Self.nears.upperBound)
    }

    /// Takes it away whole, on a cut.
    mutating func level() { self = CameraLaid() }

    /// Starts it home, at the `speed` it turns at, right and up in radians a second.
    mutating func home(at speed: SIMD2<Float> = .zero) {
        guard !goesHome, !frame.isLevel else { return }
        goesHome = true
        glide = CameraGlide(turning: frame.turn.act(SIMD3(-speed.y, speed.x, 0)))
        nearing = Glide(value: frame.near)
        // A critically damped glide from rest is fastest at its distance over e times its time.
        let angle = 2 * acos(min(abs(frame.turn.real), 1))
        seconds = max(Self.homeSeconds, angle / (Float(M_E) * Self.homePace))
    }

    /// Steps the way home.
    mutating func step(dt: Float) {
        guard goesHome, dt > 0 else { return }
        frame.turn = glide.follow(CameraRare.level, from: frame.turn, seconds: seconds, dt: dt)
        nearing.step(to: 1, over: seconds, dt: dt)
        frame.near = nearing.value
        let left = 2 * acos(min(abs(frame.turn.real), 1))
        if left < 1e-3, abs(frame.near - 1) < 1e-3 { level() }
    }
}

extension CameraLaid.Frame {
    /// The camera turned from `orientation`; less across a `wide` canvas, whose view hardly turns.
    func applied(to orientation: simd_quatf, wide: Float) -> simd_quatf {
        let laid = wide > 0 ? simd_slerp(turn, CameraRare.level, min(wide, 1)) : turn
        return simd_normalize(orientation * laid)
    }
}
