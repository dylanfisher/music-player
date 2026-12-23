import Foundation

/// A slow body under fast accents (plan item 29, slice 1). Calm music's body is slow
/// by the pace (`TrackCharacter.paceScale`, Calm Slows the Motion), which the flock's top
/// speed and forces, the flow, the orbs, the path and the camera's orbit follow; by looks that
/// hold a whole section and change over long eases; and by long camera moves (Camera Pace's
/// calm range). Music that isn't calm got none of it. Slow Body gives such music a share of
/// it: the director scales the lever by how far the music is from calm, so calm music, which
/// has the slowing already, takes none more, and by how hard it is, so hard music takes half.
/// The accents keep their own pace: the kick, the snare, the shocks, colour and its drift,
/// light, bursts, comets and cuts read nothing here. The particles a hit moves are the body's,
/// so the kernel gives them its cut back while the hit moves them (`given`). At a share of 0
/// every factor is 1 and each value is as before, bit for bit.
///
/// Slice 2 carries calm's behaviours too: the body behaves as music as calm as `calm`, the
/// music's own calm or the share of calm's top, the higher, so the swarm's calm physics, the
/// haze's forces and banks, the slow trails, the speed's spread, the field's hold, the
/// swimmers' draw and the organic forms' slow flow come in with the share. What an accent
/// reads keeps the music's own calm: the kick, the shocks, the shapes' pump, the push on the
/// form's edge, colour, the haze's white, light and the drift.
struct BodyPace: Equatable {
    /// The share of hard music's that hard music keeps (`LookDirector.hardCuts`).
    static let hardKeeps: Float = 0.5
    /// The calm a share of 1 behaves as: where calm music is fully slowed.
    static let calmTop = TrackCharacter.slowing.upperBound

    /// The share of calm's slow body the music takes, 0 to 1.
    let share: Float
    /// What the body's pace is multiplied by: at a share of 1, calm music's slowing.
    let motion: Float
    /// The calm the body behaves as, at least the music's own.
    let calm: Float

    /// The share at Slow Body `lever`, on music as `calm` and `hard` as shown, with Calm Slows
    /// the Motion at `slowing`, in a part of the track that takes `section` of it
    /// (`BodyWhen`), at most a share of 1.
    init(lever: Float, calm: Float, hardness: Float, slowing: Float, section: Float = 1) {
        let notCalm = 1 - TrackCharacter.smooth(calm, TrackCharacter.slowing)
        let hard = TrackCharacter.smooth(hardness, LookDirector.hardCuts)
        share = min(lever * notCalm * (1 - (1 - Self.hardKeeps) * hard) * section, 1)
        motion = 1 - slowing * share
        self.calm = max(calm, Self.calmTop * share)
    }

    /// What the length of a change of look, the time a look holds within a section and the
    /// least an ordinary camera move lasts are multiplied by: twice at a share of 1, as a calm
    /// track's two bars against a medium one's one and its Camera Pace's range against it.
    var lengthens: Float { 1 + share }

    /// What undoes this pace's cut for the particles a hit moves, as shares past 1: of the top
    /// speed, x, and of the force scale, y, which the soft limits part it between
    /// (`CalmForces`). Both 0 at a share of 0.
    var given: SIMD2<Float> { Self.given(motion) }
    /// The same for any cut of the pace to `motion` of it (`Ikebana.gather`).
    static func given(_ motion: Float) -> SIMD2<Float> {
        SIMD2(pow(motion, -CalmForces.topShare), pow(motion, CalmForces.topShare - 1)) - 1
    }
}

extension BodyPace {
    /// The body's pace for a frame at the panel's `base`, on music as `shown`, in a part of
    /// the track that takes `section` of the share (plan item 29, `BodyWhen.share`). Built
    /// from the values alone, not from a method on the director: at -Onone a call on the
    /// director from `onBeat` or `step` copies it onto their frames, which a test stepping the
    /// director on a pool thread's stack can't hold (ADR 0288).
    @inline(never) init(_ base: TuningValues, _ shown: TrackCharacter.Traits, _ section: Float) {
        self.init(
            lever: base.float(.slowBody), calm: shown.calm, hardness: shown.hardness,
            slowing: base.float(.calmSlowing), section: section)
    }

    /// The pace the drift, and with it the hue's turning, follows, the character's times the
    /// ambience's, and the body's, which the flock's speeds, the flow, the orbs, the path and
    /// the camera's orbit follow; and the calm the body behaves as.
    @inline(never) func paces(_ character: TrackCharacter, _ ambience: Ambience.Frame)
        -> (drift: Float, body: Float, calm: Float)
    {
        let drift = character.paceScale * ambience.pace
        return (drift, drift * motion, calm)
    }
}
