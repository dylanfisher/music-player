import Choreography

/// The kick's throw as `FlockUniforms.kickThrow` holds it (rule 17): on a kick's wave the flock's
/// particles are thrown each its own way, a short push in a direction of each one's own and a
/// strength by its number and by a band of the body new to each kick, as the snare's throw
/// picks it (`SnareThrow.throwStrength`), so some fly a little way and most barely move. Each
/// is then brought back as far as it was thrown, so a kick on every beat shakes the body's
/// grain and leaves it as tight as it was (ADR 0438). No part of the push is along one
/// way or out from one centre, so it moves no part of the body as one sheet, where the kick's
/// thump scales the whole body. The owner, 2026-12-17, on Traversable Wormhole at 0:38: "kick
/// drum looks a bit too soft", and on the snare's spray, 2026-12-16, the "kick drum is hardly
/// noticeable" beside it. Sized by the kick's wave (`Direction.kickWave`, the director's kick
/// times Kick Wave), times Kick Throw; at Kick Throw 0 there is none.
struct KickThrow {
    /// The speed a particle of strength 1 is thrown at, at size 1 and Kick Throw 1, in radii a
    /// second: three eighths of the snare's. At 3 a heavy kick's wave moved the body twice as
    /// far as the snare at Traversable Wormhole 0:38 (ADR 0438).
    static let speed: Float = 1.5
    /// The seconds the push acts over: the whole speed in its first 30 ms, on the kick.
    static let push: Float = 0.03
    /// The seconds over which the speed turns from out to back, past 0.
    static let turn: Float = 0.1
    /// The seconds over which the speed back falls to rest.
    static let settle: Float = 0.14
    /// The most speed back, as a share of the speed out: what brings each particle back as far
    /// as it was thrown, the smoothed ramps each moving half their span.
    static let back = (push + turn) / (turn + settle)
    /// How long a throw runs: a kick a beat later at 200 BPM finds it ended.
    static let seconds = push + turn + settle

    /// The running throw's age in seconds and its size.
    private var running: (age: Float, size: Float)?
    /// The throws started, which picks each one's ways and strengths.
    private var count: UInt32 = 0

    /// Starts a throw of `size`, 0 to 1, unless one is running: replacing it would end its push
    /// in a frame (rule 4).
    mutating func start(size: Float) {
        guard size > 0, running == nil else { return }
        running = (0, min(size, 1))
        count &+= 1
    }

    /// Ages the throw by `dt`, ending it once it has run its time.
    mutating func advance(dt: Float) {
        guard var thrown = running else { return }
        thrown.age += dt
        running = thrown.age > Self.seconds ? nil : thrown
    }

    /// The throw's speed by `t` seconds as a share of its most, along each particle's way:
    /// rising to 1 over the push, turning to `-back` and falling back to 0, each smooth at both
    /// ends, so it gives as much way back as out.
    static func given(_ t: Float) -> Float {
        func smooth(_ x: Float) -> Float {
            let x = min(max(x, 0), 1)
            return x * x * (3 - 2 * x)
        }
        if t < push { return smooth(t / push) }
        if t < push + turn { return 1 - (1 + back) * smooth((t - push) / turn) }
        return -back * (1 - smooth((t - push - turn) / settle))
    }

    /// The throw's lane for a step of `dt` seconds: x the acceleration a particle of strength 1
    /// takes along its way this step; y the speed it has now, out or back, which may pass the
    /// top speed; z unused; w the throw's number. All 0 with no throw,
    /// which the steer pass skips. It gives way by `giveWay`, the field's share of the motion:
    /// a field form streams the flock along its guide (ADR 0276), and a throw across it would
    /// break the stream on every beat.
    /// `lift` multiplies the throw after a bass return (`Direction.kickThrowLift`), and gives
    /// way that much less to a field: a return often comes with a change of look, and on a
    /// field form (Chubrub's ribbons at 0:49) the throw gave way whole, so the return showed
    /// nothing but the wave (ADR 0450). A lift of 1 is the throw as it was.
    func uniform(
        dt: Float, tuning t: some TuningReading, giveWay: Float = 0, lift: Float = 1
    ) -> SIMD4<Float> {
        guard let thrown = running, dt > 0 else { return .zero }
        let yielded = min(max(giveWay, 0), 1) * (1 - min(max(lift - 1, 0), 1))
        let most =
            Self.speed * FlockSpace.sphereRadius * thrown.size * t.float(.kickThrow)
            * (1 - yielded) * lift
        guard most > 0 else { return .zero }
        let next = thrown.age + dt
        let now = Self.given(next)
        return SIMD4(
            most * (now - Self.given(thrown.age)) / dt, most * abs(now), 0, Float(count % 4096))
    }

    static let source = """
        // xyz the acceleration the kick's throw gives particle `identity` at `p`, w the speed it
        // has now, which passes the top speed: a way of the particle's own, new to each kick
        // (`throwTurn`, a point in the cube), and the snare's pick of how hard
        // (`throwStrength`), so the body moves as no sheet.
        static float4 kickThrow(float3 p, uint identity, constant FlockUniforms &u) {
            if (u.kickThrow.x == 0.0 && u.kickThrow.y == 0.0) return 0.0;
            uint seed = uint(u.kickThrow.w) * 4099u;
            uint own = identity * 53u + seed;
            float3 way = throwTurn(own);
            float strength = throwStrength(p, identity, seed + 11u);
            return float4(u.kickThrow.x * strength * way,
                          u.kickThrow.y * strength * length(way));
        }

        """
}
