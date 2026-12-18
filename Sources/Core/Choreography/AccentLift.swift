import simd

/// Accent Lift (plan item 29): while Slow Body slows the body, the accents carry the pace.
/// The values the director already directs for them are multiplied, never derived again
/// (rule 7), each by 1 and its gain times the lift, the panel's Accent Lift times the body's
/// share (`BodyPace.share`): the kick and its wave, the shocks and the snare's throw, which
/// move each particle they reach, not the cloud as one; colour on a hit and the layers' hue
/// accents; the comets, the hats' sparkle and the piano's glints; and a burst's throw. Light
/// gains least, a hit's glow and its white, so the pace reads as size and colour more than
/// as flashing; the beat's whole-picture pulse, the thump that swells the cloud and the
/// camera's punch aren't lifted. A size the director gives is held to 1 or its own value,
/// the higher, and the panel's range holds each directed value. At a lift of 0, Accent Lift
/// 0 or Slow Body 0, every factor is 1 and each value is as before, bit for bit.
struct AccentLift: Equatable {
    /// The gains, at a lift of 1, of the kick's answers, colour, the flourishes and light.
    static let drums: Float = 0.8
    static let colour: Float = 0.8
    static let flourish: Float = 0.6
    static let light: Float = 0.3

    /// The directed values lifted, each with its gain.
    static let directed: [(tune: Tune, gain: Float)] = [
        (.kickWavePush, drums), (.shockKick, drums), (.snareTwistPush, drums),
        (.minorShocks, flourish), (.heatColor, colour), (.cometKick, flourish),
        (.cometGlow, flourish), (.burstKick, flourish), (.hitLight, light), (.hitWhite, light),
    ]

    /// The panel's Accent Lift times the body's share, 0 to 1.
    let lift: Float

    init(lever: Float, share: Float) { lift = lever * share }

    /// The lift for a frame at the panel's `base`, on music as `shown`, in a part that takes
    /// `section` of Slow Body's share. Built from the values alone, as `BodyPace` is.
    @inline(never) init(_ base: TuningValues, _ shown: TrackCharacter.Traits, _ section: Float) {
        self.init(lever: base.float(.accentLift), share: BodyPace(base, shown, section).share)
    }

    /// What a value of `gain` is multiplied by.
    func factor(_ gain: Float) -> Float { 1 + gain * lift }

    /// Every factor this lift gives, for the tests.
    var factors: [Float] {
        Self.directed.map { factor($0.gain) }
            + [Self.drums, Self.colour, Self.flourish].map(factor)
    }

    /// Lifts `direction`'s accents.
    @inline(never) func apply(to direction: inout Direction) {
        guard lift > 0 else { return }
        for (tune, gain) in Self.directed { direction.orchestrated[tune] *= factor(gain) }
        direction.kick = Self.held(direction.kick, factor(Self.drums))
        direction.hatSparkle = Self.held(direction.hatSparkle, factor(Self.flourish))
        for lane in 0..<4 {
            direction.glints[4 * lane + 2] = Self.held(
                direction.glints[4 * lane + 2], factor(Self.flourish))
        }
        let accents = direction.color.accents
        direction.color.accents = simd_min(
            accents * factor(Self.colour), simd_max(accents, SIMD3(repeating: 1)))
    }

    /// `value` times `factor`, held to 1 or `value`, the higher.
    static func held(_ value: Float, _ factor: Float) -> Float {
        min(value * factor, max(value, 1))
    }
}
