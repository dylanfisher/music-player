/// The flock's forces at half a fast display's rate (ADR 0536). At 120 Hz a big flock's steer and
/// the passes after it take most of the frame, and the forces change little in 8 ms. So each step
/// steers half of the particles, by their number's parity, with the seconds of two steps, and
/// moves the other half on at the velocity it has: every particle still moves each step, and its
/// forces step as they do on a 60 Hz display. Only a flock of `least` or more on a display faster
/// than `slowest` takes it; any other steps whole.
struct HalfSteer {
    /// The longest display interval in seconds with the forces at half its rate, 90 Hz: a slower
    /// display's halves would step at under 45 Hz.
    static let slowest: Float = 1 / 90

    /// The fewest particles stepped by halves: a smaller flock steps whole in the time it has.
    var least = 1_000_000
    /// Steps every particle whole, for the tests and the perf lane to hold the two apart.
    var isOff = false
    /// The display's interval, which a frame held for two of them still goes by; nil goes by the
    /// step's own seconds.
    var tick: Float?
    /// Which half the last step steered, 1 or 2, and what its uniforms were before `joined`.
    private var phase: Float = 1
    private var before: FlockUniforms?

    /// The steer's uniforms for the next half, or nil where the flock steps whole.
    func next(_ u: FlockUniforms) -> FlockUniforms? {
        guard !isOff, u.motion.x > 0, u.grid.w >= Float(least),
            (tick ?? u.motion.x) <= Self.slowest
        else { return nil }
        var joined = Self.joined(before ?? u, u)
        joined.dense.w = 3 - phase
        return joined
    }

    /// Notes the step of `u`, before `next` changed them, by a half or whole.
    mutating func stepped(_ u: FlockUniforms, half: Bool) {
        guard u.motion.x > 0 else { return }
        before = half ? u : nil
        if half { phase = 3 - phase }
    }

    /// `u` over its own seconds and those of `last`, the step before: the accelerations that give
    /// each step its share of a push are the mean of the two, so a half misses none of it, and a
    /// hit's light fades over both.
    static func joined(_ last: FlockUniforms, _ u: FlockUniforms) -> FlockUniforms {
        var joined = u
        let seconds = last.motion.x + u.motion.x
        let (a, b) = (last.motion.x / seconds, u.motion.x / seconds)
        joined.motion.x = seconds
        joined.dense.z = last.motion.x
        joined.hits.x = last.hits.x * u.hits.x
        joined.kick.y = a * last.kick.y + b * u.kick.y
        joined.breath.x = a * last.breath.x + b * u.breath.x
        joined.snare.x = a * last.snare.x + b * u.snare.x
        joined.kickThrow.x = a * last.kickThrow.x + b * u.kickThrow.x
        joined.hat.x = a * last.hat.x + b * u.hat.x
        joined.swim.y = a * last.swim.y + b * u.swim.y
        joined.swimFeel.y = a * last.swimFeel.y + b * u.swimFeel.y
        let speed = u.thrownPull.w
        joined.thrownPull = a * last.thrownPull + b * u.thrownPull
        joined.thrownPull.w = speed
        return joined
    }
}

extension FlockRenderer {
    /// The uniforms to steer half of the flock with this step, or nil to steer it whole: also
    /// until the kernel over a list, which the half is, is ready, and where the list's kernels
    /// weren't built.
    func half(of whole: FlockUniforms) -> FlockUniforms? {
        var joined = halfSteer.next(whole)
        if let half = joined,
            steerKernel != nil || pipelines.optional[.packFlock] == nil
                || pipelines.optional[.clearPacked] == nil
                || !pipelines.leanSteer(for: half).isPacked
        {
            joined = nil
        }
        halfSteer.stepped(whole, half: joined != nil)
        return joined
    }
}
