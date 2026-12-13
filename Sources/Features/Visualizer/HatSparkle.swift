import Choreography
import Foundation

/// The hat's sparkle as `FlockUniforms.hat` holds it (ADR 0326, rule 17): on a hat, a hashed
/// share of the flock, a new share each hat, is jolted a small way, each particle its own way
/// and length, and back, within about a tenth of a second, glowing while it moves. Scattered
/// points over the whole body, small and fast, where the kick's wave is a ring that carries the
/// flock out and the snare's sweep a line that shoves it across. One runs at a time.
struct HatSparkle {
    /// The share of the flock a hat jolts.
    static let share: Float = 0.15
    /// How far a sparkle of size 1 takes a particle at most, in the flock's radii, and back.
    static let shift: Float = 0.08
    /// How long a sparkle lasts, and its width in time: a particle is farthest out at half its
    /// length, soon after the hat, since the tracker hears a hat 52 ms late.
    static let seconds: Float = 0.08
    static let width: Float = 0.02
    /// The light of a jolted particle at its farthest, at size 1.
    static let light: Float = 10

    /// The running sparkle's age in seconds and its size.
    private var running: (age: Float, size: Float)?
    /// The sparkles started, which picks each one's share.
    private var count: UInt32 = 0

    /// Starts a sparkle of `size` unless one is running: replacing it would end its force in a
    /// frame (rule 4).
    mutating func start(size: Float) {
        guard size > 0, running == nil else { return }
        running = (0, min(size, 1))
        count &+= 1
    }

    mutating func advance(dt: Float) {
        guard var sparkle = running else { return }
        sparkle.age += dt
        running = sparkle.age > Self.seconds ? nil : sparkle
    }

    /// A jolted particle's move out at `age`, over the most, and its speed's, per second.
    private static func move(_ age: Float) -> (out: Float, speed: Float) {
        let x = (age - seconds / 2) / width
        let out = exp(-x * x)
        return (out, -2 * x / width * out)
    }

    /// The lane for a step of `dt`: x the acceleration that gives a jolted particle the speed
    /// of its move now, from the speed it had a step ago, in world units a second squared
    /// along its own way; y which share it is; z its light; w its speed now, which passes the
    /// top speed. All 0 with no sparkle, which the steer pass skips.
    func uniform(dt: Float) -> SIMD4<Float> {
        guard let sparkle = running, dt > 0 else { return .zero }
        let most = Self.shift * FlockSpace.sphereRadius * sparkle.size
        let now = Self.move(sparkle.age)
        let before = Self.move(sparkle.age - dt)
        return SIMD4(
            most * (now.speed - before.speed) / dt, Float(count % 4096),
            max(Self.light * sparkle.size * now.out, 1e-6), most * abs(now.speed))
    }

    static let source = """
        // Whether the particle `identity` is among this hat's share, 1 or 0; 0 with no hat.
        static float hatShare(uint identity, constant FlockUniforms &u) {
            if (u.hat.z <= 0.0) return 0.0;
            return random01(identity * 29u + uint(u.hat.y) * 7919u) < \(share) ? 1.0 : 0.0;
        }

        // The acceleration a hat's sparkle gives a particle of its share, `identity`, along a
        // way of its own of up to unit length.
        static float3 hatJolt(uint identity, constant FlockUniforms &u) {
            uint seed = identity * 29u + uint(u.hat.y) * 7919u;
            return u.hat.x * inBall(random01(seed + 1u), random01(seed + 2u), random01(seed + 3u));
        }

        """
}
