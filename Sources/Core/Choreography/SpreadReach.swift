import Foundation

/// Speed Spread at its top (plan entry 7, ADR 0464). The owner, round 5, on Gravitational
/// Arch 4:39 at Speed Spread 1.5: "some pixels barely moving, others moving very fast ... push
/// the interplay of extreme speeds further in all kinds of music". The director's Speed Spread
/// is narrower on hard music (0.33 to 0.77 in his frames); this lets it reach the range's top.
///
/// A slow wander, its phase drawn per track, swings each value toward the top near the
/// wander's peak. How much of the swing reaches up grows with the music's hardness and with
/// Slow Body's share (plan item 29), so hard music and a slow body under fast accents reach
/// it more often and longer; at the peak every music reaches the top. It comes in with the
/// director's ease at a track's start, and a new track's phase eases in.
struct SpreadReach {
    /// The value at the wander's peak: Speed Spread's top.
    static let top = Float(Tune.speedSpread.range.upperBound)
    /// The wander's period in seconds.
    static let seconds: Float = 71
    /// The share of the wander's swing, from its peak down, over which the value rises to the
    /// top: on calm, soft music, and what hard music and a whole slow body each add.
    static let calmOpen: Float = 0.3
    static let hardOpen: Float = 0.3
    static let bodyOpen: Float = 0.3
    /// The most the reach moves in a second, so a new track's phase eases in (rule 4).
    static let easing: Float = 0.5
    /// The stream's salt, apart from the director's own.
    static let salt: UInt32 = 0x0464_5D1A

    private var seed: UInt32?
    private var phase: Float = 0
    private var clock: Float = 0
    /// The reach shown, eased toward the wander's.
    private var reached: Float = 0

    /// A new `seed` draws the wander's phase and starts its clock.
    mutating func follow(seed: UInt32) {
        guard seed != self.seed else { return }
        self.seed = seed
        var random = SeededRandom(seed: seed ^ Self.salt)
        phase = 2 * Float.pi * random.next()
        clock = 0
    }

    /// How far toward the top a value goes with the wander at `swing`, 0 at its trough to 1
    /// at its peak, on music `hard` (0 to 1) under a slow body's `body` share.
    static func reach(swing: Float, hard: Float, body: Float) -> Float {
        let open = calmOpen + hardOpen * min(max(hard, 0), 1) + bodyOpen * min(max(body, 0), 1)
        let x = min(max((swing - (1 - open)) / open, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// `spread` taken toward the top for a step of `dt`, by the wander and the ease in `fade`.
    mutating func step(_ spread: Float, hard: Float, body: Float, fade: Float, dt: Float)
        -> Float
    {
        if dt > 0 { clock += dt }
        let swing = 0.5 + 0.5 * sin(2 * Float.pi * clock / Self.seconds + phase)
        let aim = Self.reach(swing: swing, hard: hard, body: body) * fade
        reached += min(max(aim - reached, -Self.easing * dt), Self.easing * dt)
        return spread + (Self.top - spread) * reached
    }
}

extension Director {
    /// The directed Speed Spread: the orchestrator's, scaled by the body's calm as the ease
    /// `fade` comes in, then taken toward the top by `SpreadReach`. Out of line, so `step`'s
    /// frame stays small.
    @inline(never)
    mutating func reachSpread(
        _ orchestrated: Float, fade: Float, calm: Float, base: TuningValues, dt: Float
    ) -> Float {
        let range = Tune.speedSpread.range
        let scaled = min(
            max(orchestrated * (1 + fade * ((0.65 + 0.9 * calm) - 1)), Float(range.lowerBound)),
            Float(range.upperBound))
        heardSnare.spreadReach.follow(seed: trackSeed)
        let body = BodyPace(base, shown, bodyWhen.share).share
        let hard = TrackCharacter.smooth(shown.hardness, LookDirector.hardCuts)
        return heardSnare.spreadReach.step(scaled, hard: hard, body: body, fade: fade, dt: dt)
    }
}
