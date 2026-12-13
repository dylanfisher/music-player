import Choreography

/// The snare's twist as `FlockUniforms.snare` holds it (ADR 0296, rule 17): two thin fronts that
/// leave the plane through the center across the formations' axis, one each way along it, and
/// turn what they pass about the axis by `angle` times the twist's size, in its sense, back to
/// the speed it had once the front has gone. Faster and thinner than the kick's wave, and a turn
/// about an axis where the kick's is a push out from a point. One runs at a time.
struct SnareTwist {
    /// The fronts' speed along the axis and their width, in the flock's radii: they reach the
    /// flock's edge in a sixth of a second, three times as fast as the kick's wave, and pass a
    /// particle in about six frames at 60 fps, which the steer pass's step still follows.
    static let speed: Float = 6
    static let width: Float = 0.3
    /// How far a twist of size 1 turns what it passes, in radians: at the flock's edge a
    /// particle moves 0.15 radii, under the kick's wave's 0.2.
    static let angle: Float = 0.15
    /// The light of the band the twist turns, at size 1, under the kick's wave's 1.2.
    static let light: Float = 0.8
    /// The fronts end this far from the center along the axis, in the flock's radii, two
    /// widths past the flock's edge, where their tails have left every particle.
    static let reach: Float = 1 + 2 * width

    /// The running twist's age in seconds and its size, signed by its sense.
    private var running: (age: Float, size: Float)?

    /// Starts a twist of `size`, signed by the way it turns, unless one is running: replacing
    /// it would end its force in a frame (rule 4).
    mutating func start(size: Float) {
        guard size != 0, running == nil else { return }
        running = (0, min(max(size, -1), 1))
    }

    /// Ages the twist by `dt`, ending it once its fronts have passed `reach`.
    mutating func advance(dt: Float) {
        guard var twist = running else { return }
        twist.age += dt
        running = Self.speed * twist.age > Self.reach ? nil : twist
    }

    /// x the angle the twist turns what it passes, signed, times Snare Twist Push; y its
    /// fronts' distance from the center along the axis, in world units; z its bands' light; w the share of the
    /// speed it adds that may pass the top speed. All 0 with no twist, which the steer pass
    /// skips.
    func uniform(tuning t: some TuningReading) -> SIMD4<Float> {
        guard let twist = running else { return .zero }
        let radius = FlockSpace.sphereRadius
        return SIMD4(
            Self.angle * twist.size * t.float(.snareTwistPush),
            Self.speed * twist.age * radius, Self.light * abs(twist.size),
            t.float(.snareSpeedAllowance))
    }

    static let source = """
        // xyz the acceleration the snare's twist gives a particle at `p`, w the speed it adds,
        // which the snare's speed allowance lets past the top speed. A front of width W
        // crossing at `pace` widths a second turns a particle at `ω = K · exp(-x²)`, x its
        // distance from the nearer front in widths along the axis and K = angle · pace / √π,
        // so it turns by the angle in all. The turn rises from 0 as the fronts leave the
        // center, times `risen`, so nothing jumps at the snare. The acceleration about the axis
        // through the center is that turn's whole change, the rise's with the front's, so a
        // particle near the center, which only the rise passes, ends at the speed it had too.
        static float4 snareTwist(float3 p, constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            float3 axis = u.axis.xyz;
            float across = (abs(dot(p, axis)) - u.snare.y) / \(width * FlockSpace.sphereRadius);
            float risen = 1.0 - exp(-u.snare.y / \(FlockWaveShaders.rise * width * FlockSpace.sphereRadius));
            float pace = \(speed / width);
            float turning = u.snare.x * pace * \(1 / Float.pi.squareRoot());
            float bump = exp(-across * across);
            float change = (1.0 - risen) / \(FlockWaveShaders.rise) + 2.0 * across * risen;
            float3 around = cross(axis, p);
            return float4(
                turning * bump * pace * change * around,
                abs(turning) * risen * bump * length(around));
        }

        // The light of the bands the snare's twist turns at `p`: its own, by how fast it turns
        // there and how far the particle is from the axis, so what the twist moves lights.
        static float snareGlow(float3 p, constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            float3 axis = u.axis.xyz;
            float across = (abs(dot(p, axis)) - u.snare.y) / \(width * FlockSpace.sphereRadius);
            float risen = 1.0 - exp(-u.snare.y / \(FlockWaveShaders.rise * width * FlockSpace.sphereRadius));
            float aside = length(cross(axis, p)) / \(FlockSpace.sphereRadius);
            return u.snare.z * risen * exp(-across * across) * saturate(aside);
        }

        """
}
