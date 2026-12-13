import Choreography

/// The snare's sweep as `FlockUniforms.snare`, `snareTravel` and `snareShove` hold it (ADR 0296,
/// rule 17): a thin flat front, a plane facing across the frame, that crosses the whole flock
/// from one side of the frame to the other, and shoves what it passes along the frame's up, by
/// `shift` times the sweep's size, back to the speed it had once the front has gone, so the
/// flock's own forces bring it back. Each snare crosses the other way and shoves the other way,
/// so a backbeat's snares snap the flock up and then down. The front is seen side on wherever
/// the camera is, as a line of light. Against the kick's wave, a crack where the kick is a
/// thump: a plane where the wave is a shell, a shove across where it pushes out, three and a
/// half times as fast and under two thirds as wide, with a brighter, narrower glow. One runs at a time.
struct SnareSweep {
    /// The front's speed and its width, in the flock's radii: it crosses the flock's diameter
    /// in under a third of a second, three and a half times as fast as the kick's wave, and
    /// passes a particle in about five frames at 60 fps, which the steer pass's step still
    /// follows.
    static let speed: Float = 7
    static let width: Float = 0.25
    /// How far a sweep of size 1 shoves what it passes, in the flock's radii, where the kick's
    /// wave carries 0.2.
    static let shift: Float = 0.5
    /// The light of the line at the front, at size 1, where the kick's wave's is 1.2, and how
    /// many times narrower than the front's push it is.
    static let light: Float = 6
    static let narrowing: Float = 2
    /// The front starts this far from the center, in the flock's radii, inside the flock's
    /// edge where its bulk begins, so it is seen at the snare, its push rising from 0 there (a
    /// start at the edge first showed 70 ms late); it ends `reach` past the center, two widths
    /// past the far edge, where its push touches no particle.
    static let edge: Float = 0.7
    static let reach: Float = 1 + 2 * width

    /// The running sweep's age in seconds and its size, signed by its way.
    private var running: (age: Float, size: Float)?

    /// Starts a sweep of `size`, signed by its way, unless one is running: replacing it would
    /// end its force in a frame (rule 4).
    mutating func start(size: Float) {
        guard size != 0, running == nil else { return }
        running = (0, min(max(size, -1), 1))
    }

    /// Ages the sweep by `dt`, ending it once its front has crossed to `reach` on the far side.
    mutating func advance(dt: Float) {
        guard var sweep = running else { return }
        sweep.age += dt
        running = Self.speed * sweep.age > Self.edge + Self.reach ? nil : sweep
    }

    /// The sweep's lanes for a frame seen by `camera`. `snare`: x how far it shoves what it
    /// passes, in world units, times Snare Twist Push; y its front's distance from the center
    /// along its travel, in world units, from `-edge`; z its line's light; w the share of the
    /// speed it adds that may pass the top speed. `travel`: xyz the way the front crosses, the
    /// camera's right signed by the sweep's way. `shove`: xyz the way it shoves, the camera's
    /// up signed the same. All 0 with no sweep, which the steer pass skips.
    func uniform(tuning t: some TuningReading, camera: FlockCamera) -> (
        snare: SIMD4<Float>, travel: SIMD4<Float>, shove: SIMD4<Float>
    ) {
        guard let sweep = running else { return (.zero, .zero, .zero) }
        let radius = FlockSpace.sphereRadius
        let way: Float = sweep.size < 0 ? -1 : 1
        return (
            SIMD4(
                Self.shift * radius * abs(sweep.size) * t.float(.snareTwistPush),
                (Self.speed * sweep.age - Self.edge) * radius, Self.light * abs(sweep.size),
                t.float(.snareSpeedAllowance)),
            SIMD4(way * camera.right, 0), SIMD4(way * camera.up, 0)
        )
    }

    /// The front's width, its start's distance from the center and the width it rises over,
    /// in world units, as the shader reads them.
    private static let wide = width * FlockSpace.sphereRadius
    private static let from = edge * FlockSpace.sphereRadius
    private static let rising = FlockWaveShaders.rise * wide

    static let source = """
        // xyz the acceleration the snare's sweep gives a particle at `p`, w the speed it adds,
        // which the snare's speed allowance lets past the top speed. A front of width W
        // crossing at `pace` widths a second carries a particle along the shove at
        // `K · exp(-x²)`, x its distance ahead of the front in widths, K = shift · pace / √π,
        // so it moves the shift in all and ends at the speed it had. The carry rises from 0 as
        // the front leaves its start inside the flock's edge, times `risen`, so nothing jumps at the
        // snare. The acceleration is that speed's whole change, the rise's with the front's.
        static float4 snareSweep(float3 p, constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            float across = (dot(p, u.snareTravel.xyz) - u.snare.y) / \(wide);
            float risen = 1.0 - exp(-(u.snare.y + \(from)) / \(rising));
            float pace = \(speed / width);
            float carried = u.snare.x * pace * \(1 / Float.pi.squareRoot());
            float bump = exp(-across * across);
            float change = (1.0 - risen) / \(FlockWaveShaders.rise) + 2.0 * across * risen;
            return float4(
                carried * bump * pace * change * u.snareShove.xyz, carried * risen * bump);
        }

        // The light of the snare's front at `p`: a line narrower than its push, at the front.
        static float snareGlow(float3 p, constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            float across = \(narrowing) * (dot(p, u.snareTravel.xyz) - u.snare.y) / \(wide);
            float risen = 1.0 - exp(-(u.snare.y + \(from)) / \(rising));
            return u.snare.z * risen * exp(-across * across);
        }

        """
}
