import Choreography

/// The kick's pushes as `FlockUniforms.kick` holds them (ADR 0292, rule 17): the wave's and the
/// thump's forces in the steer pass, and how much of the speed they add may pass the top speed.
/// The thump pushes every particle out from the center in proportion to its distance as the
/// thump's share rises, and back as it falls, so it needs the share at the last step.
struct KickPush {
    /// How fast the thump carries a particle out at a share of 1 and Thump Push 1, in its
    /// distances from the center a second.
    static let thumpPace: Float = 4

    /// The thump's share at the last step that moved.
    private var lastThump: Float = 0
    /// The kick's throw, each particle its own way, started with each kick's wave.
    var thrown = KickThrow()
    /// The same throw travelling through the body, started with each kick's wave while Hits
    /// Travel is above 0 (ADR 0445).
    var travel = KickTravel()

    /// The uniform for a step of `dt` seconds with the thump's share at `thump`, the panel's
    /// Thump times the kick and the low orb's eased onset.
    @inline(never)
    mutating func uniform(thump: Float, dt: Float, tuning t: some TuningReading) -> SIMD4<Float> {
        let push = t.float(.thumpPush) * Self.thumpPace
        let rising = dt > 0 ? push * (thump - lastThump) / dt : 0
        if dt > 0 { lastThump = thump }
        return SIMD4(t.float(.kickWavePush), rising, push * thump, t.float(.kickSpeedAllowance))
    }
}
