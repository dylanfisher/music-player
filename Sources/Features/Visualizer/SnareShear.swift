import Choreography
import Foundation

/// The snare's crack as `FlockUniforms.snare`, `snareWay` and `snareAxis` hold it (ADR 0356,
/// rule 17): the whole flock is sheared across the frame at once, what lies above its middle
/// thrown one way along the camera's right and what lies below the other, and the shear rings
/// down in a few swings within half a second. Each snare shears the other way. Against the
/// kick, which pushes out from the center and comes back, a snap sideways that wobbles: it
/// moves the whole body in its first 40 ms, where the kick's wave takes a third of a second
/// to cross it. One runs at a time.
struct SnareShear {
    /// The shear's most at size 1: what lies a radius above the middle is carried this many
    /// radii along the camera's right, and what lies a radius below as far the other way.
    static let shear: Float = 0.6
    /// The swings a second it rings at, the seconds its ringing dies over by e, and the
    /// seconds its strike rises over, so nothing jumps at the snare.
    static let ring: Float = 5
    static let decay: Float = 0.12
    static let attack: Float = 0.01
    /// How long a shear runs: by then it has rung down to under 3% of its most.
    static let seconds: Float = 0.45
    /// The light on what it moves, at size 1 and the shear's fastest, as the hat's sparkle
    /// lights what it jolts.
    static let light: Float = 6

    /// The shear's shape over its age `t` in seconds, its most 1.
    static func strain(_ t: Float) -> Float {
        guard t > 0 else { return 0 }
        let onset = 1 - exp(-t / attack)
        return onset * onset * exp(-t / decay) * sin(2 * Float.pi * ring * t) / most
    }

    /// The most of the unscaled shape, which `strain` divides by.
    private static let most: Float = stride(from: Float(0), to: 0.2, by: 0.0005).map {
        let onset = 1 - exp(-$0 / attack)
        return onset * onset * exp(-$0 / decay) * sin(2 * Float.pi * ring * $0)
    }.max()!

    /// The fastest the shape changes, a second, which the light is measured against.
    private static let fastest: Float = stride(from: Float(0), to: 0.2, by: 0.0005).map {
        abs(strain($0 + 0.0005) - strain($0)) / 0.0005
    }.max()!

    /// The running shear's age in seconds and its size, signed by its way, and the shear's
    /// rate over the last step, which the next step's acceleration changes.
    private var running: (age: Float, size: Float)?
    private var lastRate: Float = 0

    /// Starts a shear of `size`, signed by its way, unless one is running: replacing it would
    /// end its swing in a frame (rule 4).
    mutating func start(size: Float) {
        guard size != 0, running == nil else { return }
        running = (0, min(max(size, -1), 1))
        lastRate = 0
    }

    /// Ages the shear by `dt`, ending it once it has rung down.
    mutating func advance(dt: Float) {
        guard var shear = running else { return }
        shear.age += dt
        running = shear.age > Self.seconds ? nil : shear
    }

    /// The shear's lanes for a step of `dt` seconds seen by `camera`. `snare`: x the
    /// acceleration along the shear's way per unit of height along its axis, so a free
    /// particle follows the shear's shape exactly; y the shear's rate over the step, per unit
    /// of height, for the speed it adds; z the light, at the shear's fastest its size times
    /// `light`; w the share of the speed it adds that may pass the top speed. `way`: xyz the
    /// camera's right signed by the shear's way; `axis`: xyz the camera's up. All 0 with no
    /// shear, which the steer pass skips.
    mutating func uniform(dt: Float, tuning t: some TuningReading, camera: FlockCamera) -> (
        snare: SIMD4<Float>, way: SIMD4<Float>, axis: SIMD4<Float>
    ) {
        guard let shear = running, dt > 0 else { return (.zero, .zero, .zero) }
        let most = Self.shear * abs(shear.size) * t.float(.snareTwistPush)
        let rate = most * (Self.strain(shear.age + dt) - Self.strain(shear.age)) / dt
        let pushed = (rate - lastRate) / dt
        lastRate = rate
        let way: Float = shear.size < 0 ? -1 : 1
        return (
            SIMD4(
                pushed, rate,
                Self.light * abs(shear.size) * min(abs(rate) / (most * Self.fastest + 1e-6), 1),
                t.float(.snareSpeedAllowance)),
            SIMD4(way * camera.right, 0), SIMD4(camera.up, 0)
        )
    }

    static let source = """
        // xyz the acceleration the snare's shear gives a particle at `p`, w the speed it adds,
        // which the snare's speed allowance lets past the top speed: along the shear's way in
        // proportion to its height along the axis, so the flock skews across the frame.
        static float4 snareShear(float3 p, constant FlockUniforms &u) {
            if (u.snare.x == 0.0 && u.snare.y == 0.0) return 0.0;
            float height = dot(p, u.snareAxis.xyz);
            return float4(u.snare.x * height * u.snareWay.xyz, abs(u.snare.y * height));
        }

        // The light of the snare's shear at `p`: on what it moves, most at the top and the
        // bottom, which move most.
        static float snareGlow(float3 p, constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            return u.snare.z * min(abs(dot(p, u.snareAxis.xyz)) / \(FlockSpace.sphereRadius), 1.0);
        }

        """
}
