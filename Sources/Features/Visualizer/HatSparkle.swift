import Choreography
import Foundation

/// The hat's sparkle as `FlockUniforms.hat` holds it (ADR 0326, rule 17): on a hat, a hashed
/// share of the flock, a new share each hat, is jolted a small way, each particle its own way
/// and length, and back, within about a tenth of a second. Its light rises over `rise` and
/// fades over `fall` (ADR 0403): lit only while it moved, it blinked in two frames. Scattered
/// points over the whole body, small, where the kick's wave is a ring that carries the flock
/// out and the snare's throw casts particles across. One runs at a time, until its light is
/// out.
struct HatSparkle {
    /// The share of the flock a hat jolts.
    static let share: Float = 0.1
    /// How far a sparkle of size 1 takes a particle at most, in the flock's radii, and back.
    static let shift: Float = 0.08
    /// How long a sparkle lasts, and its width in time: a particle is farthest out at half its
    /// length, soon after the hat, since the tracker hears a hat 52 ms late.
    static let seconds: Float = 0.08
    static let width: Float = 0.02
    /// The light of a jolted particle at its brightest, at size 1.
    static let light: Float = 4
    /// The seconds the light takes to rise to its brightest, and to fade out from it: together
    /// shorter than `HeardHat.gapSeconds`, so the next hat finds this sparkle ended.
    static let rise: Float = 0.06
    static let fall: Float = 0.3

    /// The running sparkle's age in seconds, its size, and the share of its light it keeps.
    private var running: (age: Float, size: Float, light: Float)?
    /// The sparkles started, which picks each one's share.
    private var count: UInt32 = 0

    /// Starts a sparkle of `size`, lit at `light` of its size's light, unless one is running:
    /// replacing it would end its force and its light in a frame (rule 4).
    mutating func start(size: Float, light: Float) {
        guard size > 0, running == nil else { return }
        running = (0, min(size, 1), light)
        count &+= 1
    }

    mutating func advance(dt: Float) {
        guard var sparkle = running else { return }
        sparkle.age += dt
        running = sparkle.age > Self.rise + Self.fall ? nil : sparkle
    }

    /// The light at `age`, over its brightest: a smooth rise over `rise`, a smooth fall over
    /// `fall`.
    static func glow(_ age: Float) -> Float {
        func smooth(_ x: Float) -> Float {
            let t = min(max(x, 0), 1)
            return t * t * (3 - 2 * t)
        }
        return age < rise ? smooth(age / rise) : 1 - smooth((age - rise) / fall)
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
    /// top speed. x and w are 0 once the jolt's `seconds` are past, while its light fades. All
    /// 0 with no sparkle, which the steer pass skips.
    func uniform(dt: Float) -> SIMD4<Float> {
        guard let sparkle = running, dt > 0 else { return .zero }
        let light = max(
            Self.light * sparkle.size * sparkle.light * Self.glow(sparkle.age), 1e-6)
        guard sparkle.age <= Self.seconds else { return SIMD4(0, Float(count % 4096), light, 0) }
        let most = Self.shift * FlockSpace.sphereRadius * sparkle.size
        let now = Self.move(sparkle.age)
        let before = Self.move(sparkle.age - dt)
        return SIMD4(
            most * (now.speed - before.speed) / dt, Float(count % 4096), light,
            most * abs(now.speed))
    }

    static let source = """
        // Whether the particle `identity` on stereo side `side` is among this hat's
        // share, 1 or 0; 0 with no hat. Panned, the share is larger on the hat's side and
        // smaller on the other (ADR 0444).
        static float hatShare(uint identity, float side, constant FlockUniforms &u) {
            if (u.hat.z <= 0.0) return 0.0;
            float share = u.stereoLight.z != 0.0
                ? \(share) * stereoHitSide(side, u.stereoLight.z) : \(share);
            return random01(identity * 29u + uint(u.hat.y) * 7919u) < share ? 1.0 : 0.0;
        }

        // The acceleration a hat's sparkle gives a particle of its share, `identity`, along a
        // way of its own of up to unit length.
        static float3 hatJolt(uint identity, constant FlockUniforms &u) {
            uint seed = identity * 29u + uint(u.hat.y) * 7919u;
            float3 drawn = random3(seed + 1u);
            return u.hat.x * inBall(drawn.x, drawn.y, drawn.z);
        }

        """
}
