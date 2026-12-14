import Choreography
import simd

/// The flock as a body a kick throws (ADR 0334, rule 17): the bound's centre, a damped spring
/// about the flock's own centre, which each new kick throws across the view. While it is out,
/// the bound is an ellipsoid squashed along the throw with its volume kept, so the ball flattens
/// at the far end and rounds again as it springs back. The steer pass's bound and the field
/// forms' guides follow the centre, so nothing is moved where it is drawn.
struct ThrownBody {
    /// The spring's period in seconds and its damping ratio: a ball that bounces back past its
    /// rest once or twice and settles inside a bar.
    static let period: Float = 0.9
    static let damping: Float = 0.3
    /// How far a kick of hardness 1 throws the centre at Body Throw 1, in the bound's reach.
    static let throwReach: Float = 0.15
    /// The farthest the centre goes, in the reach, however hard the kicks fall.
    static let mostReach: Float = 0.25
    /// How much the bound flattens along the throw with the centre out at `throwReach`.
    static let squashDepth: Float = 0.35
    /// The onset's share a kick rises past to throw, and falls under before the next may: a
    /// full onset eases to about 0.34 in its first frame.
    static let onsetRise: Float = 0.2
    static let onsetFall: Float = 0.08

    private(set) var center = SIMD3<Float>.zero
    private var velocity = SIMD3<Float>.zero
    private var armed = true
    private var thrownCount: Float = 0

    /// The uniforms for a step of `dt` seconds. `thrown`: xyz the bound's centre, w its squash
    /// along the way to it, 1 for none. `pull`: xyz the centre's acceleration over the step,
    /// which every particle takes too, so the flock goes with its bound as one body, and w the
    /// centre's speed, of which the kick's allowance may pass the top speed. `onset` is the low
    /// orb's eased onset, 0 to 1, `hardness` the kick's, `lever` the panel's Body Throw, `reach`
    /// the bound's, and `right` and `up` the camera's, so the throw crosses the view. At a lever
    /// of 0, with the centre at rest, they are (0, 0, 0, 1) and 0.
    @inline(never)
    mutating func uniforms(
        dt: Float, onset: Float, hardness: Float, lever: Float, reach: Float,
        right: SIMD3<Float>, up: SIMD3<Float>
    ) -> (thrown: SIMD4<Float>, pull: SIMD4<Float>) {
        let omega = 2 * Float.pi / Self.period
        let before = velocity
        if onset < Self.onsetFall { armed = true }
        if armed, onset > Self.onsetRise, lever > 0 {
            armed = false
            thrownCount += 1
            // Each throw turned by the golden angle from the last, so the body never bounces
            // along one line.
            let turn = 2 * Float.pi * (thrownCount * 0.618_034).truncatingRemainder(dividingBy: 1)
            let way = cos(turn) * right + sin(turn) * up
            velocity += way * lever * min(max(hardness, 0), 1.5) * Self.throwReach * reach * omega
        }
        guard dt > 0 else { return (SIMD4(center, squash(reach)), .zero) }
        // Semi-implicit Euler: stable for the spring at any frame rate under its period.
        velocity += (-omega * omega * center - 2 * Self.damping * omega * velocity) * dt
        center += velocity * dt
        let most = Self.mostReach * reach
        let out = simd_length(center)
        if out > most {
            // Held at the farthest, it loses its speed outward there.
            center *= most / out
            let way = center / most
            velocity -= max(simd_dot(velocity, way), 0) * way
        }
        guard lever > 0 || simd_length(center) > 1e-6 * reach else {
            (center, velocity) = (.zero, .zero)
            return (SIMD4(0, 0, 0, 1), .zero)
        }
        return (
            SIMD4(center, squash(reach)), SIMD4((velocity - before) / dt, simd_length(velocity))
        )
    }

    private func squash(_ reach: Float) -> Float {
        1 - Self.squashDepth * min(simd_length(center) / max(Self.throwReach * reach, 1e-6), 1)
    }

    static let source = """
        // The thrown body's bound (ADR 0334): an ellipsoid squashed by `thrown.w` along the way
        // to its centre and stretched across it, its volume kept. `r` takes the distance from
        // the centre in the sphere's measure, and `from` the way the wall pushes back at that
        // length, so the bound's spring reads both as it reads a sphere's.
        static void thrownBound(float4 thrown, thread float3 &from, thread float &r) {
            float out = length(thrown.xyz);
            if (out < 1e-6) return;
            float3 axis = thrown.xyz / out;
            float squash = thrown.w;
            float along = dot(from, axis);
            float3 across = from - along * axis;
            float wide = sqrt(squash);
            r = length(along / squash * axis + across * wide);
            float3 slope = along / (squash * squash) * axis + across * squash;
            from = r * slope / max(length(slope), 1e-6);
        }

        """
}
