/// A slow body under fast accents (plan item 29, slice 1). Calm music's body is slow
/// by the pace (`TrackCharacter.paceScale`, Calm Slows the Motion), which the flock's top
/// speed and forces, the flow, the orbs, the path and the camera's orbit follow; by looks that
/// hold a whole section and change over long eases; and by long camera moves (Camera Pace's
/// calm range). Music that isn't calm got none of it. Slow Body gives such music a share of
/// it: the director scales the lever by how far the music is from calm, so calm music, which
/// has the slowing already, takes none more, and by how hard it is, so hard music takes half.
/// The accents keep their own pace: the kick, the snare, the shocks, colour and its drift,
/// light, bursts, comets and cuts read nothing here. At a share of 0 every factor is 1 and
/// each value is as before, bit for bit.
struct BodyPace: Equatable {
    /// The share of hard music's that hard music keeps (`LookDirector.hardCuts`).
    static let hardKeeps: Float = 0.5

    /// The share of calm's slow body the music takes, 0 to 1.
    let share: Float
    /// What the body's pace is multiplied by: at a share of 1, calm music's slowing.
    let motion: Float

    /// The share at Slow Body `lever`, on music as `calm` and `hard` as shown, with Calm Slows
    /// the Motion at `slowing`.
    init(lever: Float, calm: Float, hardness: Float, slowing: Float) {
        let notCalm = 1 - TrackCharacter.smooth(calm, TrackCharacter.slowing)
        let hard = TrackCharacter.smooth(hardness, LookDirector.hardCuts)
        share = lever * notCalm * (1 - (1 - Self.hardKeeps) * hard)
        motion = 1 - slowing * share
    }

    /// What the length of a change of look, the time a look holds within a section and the
    /// least an ordinary camera move lasts are multiplied by: twice at a share of 1, as a calm
    /// track's two bars against a medium one's one and its Camera Pace's range against it.
    var lengthens: Float { 1 + share }
}

extension BodyPace {
    /// The body's pace for a frame at the panel's `base`, on music as `shown` (plan item 29).
    /// Built from the values alone, not from a method on the director: at -Onone a call on the
    /// director from `onBeat` or `step` copies it onto their frames, which a test stepping the
    /// director on a pool thread's stack can't hold (ADR 0288).
    @inline(never) init(_ base: TuningValues, _ shown: TrackCharacter.Traits) {
        self.init(
            lever: base.float(.slowBody), calm: shown.calm, hardness: shown.hardness,
            slowing: base.float(.calmSlowing))
    }

    /// The pace the drift, and with it the hue's turning, follows, the character's times the
    /// ambience's, and the body's, which the flock's speeds, the flow, the orbs, the path and
    /// the camera's orbit follow.
    @inline(never) func paces(_ character: TrackCharacter, _ ambience: Ambience.Frame)
        -> (drift: Float, body: Float)
    {
        let drift = character.paceScale * ambience.pace
        return (drift, drift * motion)
    }
}
