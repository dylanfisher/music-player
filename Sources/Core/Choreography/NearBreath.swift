import Foundation

/// Near Breath (ADR 0517, plan entry 17): the breath from close to a lit body or inside it. The
/// pulse's breath swells the body out from its center (ADR 0357), which reads at its outline,
/// and close in the outline is out of the frame. So as far as the camera is close, calm music's
/// particles ease apart from their neighbors and together again wherever they are. Apart, the
/// density they settle at falls, their separation and the flow's strength rise, and a field
/// form's stream loosens; together, the reverse, and a calm haze's banks draw the particles in
/// and open the dark between them. Each particle answers the crowd beside it, so the body has no
/// one way to go.
///
/// One breath takes whole bars of a locked clock, 8 s at least, and its own time without one. It
/// gives way to a heard kick, to what holds the flock, and to a lack of music. It adds no light.
/// At Near Breath 0 nothing changes. Values in, values out.
struct NearBreath {
    /// The fewest seconds of a breath, which takes the first power of two of bars as long, and
    /// how long one takes with no locked clock.
    static let leastSeconds: Float = 8
    static let freeSeconds: Float = 10
    /// The camera's distance from the flock's center, in the flock's radii, or a field form's as
    /// far as the camera follows one: whole at the near end, none at the far, a little inside
    /// where the outline fills the frame.
    static let near: ClosedRange<Float> = 0.9...1.4
    /// What each is multiplied by at a whole swell apart, and divided by at a whole one together:
    /// the settling density, the separation, the banks' pull, the flow's strength and a field
    /// form's looseness.
    static let settle: Float = 0.55
    static let part: Float = 1.25
    static let bank: Float = 0.25
    static let flow: Float = 1.6
    static let loosen: Float = 2
    /// How much of the settling density's change a whole swell together takes: the whole of it
    /// packed a haze into an even fog, and so, less, did 0.6.
    static let gather: Float = 0.2
    /// What the rate a haze's drift takes the particles at is multiplied by, together: at its
    /// own the banks take most of a minute to draw them in.
    static let steer: Float = 3
    /// The seconds it comes in and goes over, and those its phase takes to come to the clock's,
    /// longer on a clock not yet sure of its beat.
    static let easeSeconds: Float = 4
    static let phaseSeconds: Float = 6

    /// How far the breath shows now, 0 to 1, times the lever.
    private(set) var share: Float = 0
    /// Where in the breath it is, 0 up to 1: together at 0, apart at a half.
    private(set) var phase: Float = 0

    /// How far apart the particles are now, -1 together to 1 apart, by the share.
    var swell: Float { -cos(2 * .pi * phase) * share }

    /// How close a camera `distance` radii from the center is, 0 to 1.
    static func closeness(_ distance: Float) -> Float { 1 - TrackCharacter.smooth(distance, near) }

    /// Steps `dt` toward `aim`, the share it should show, on `clock`.
    mutating func step(aim: Float, clock: BeatClock, dt: Float) {
        share += (aim - share) * SongCues.share(dt, Self.easeSeconds)
        if share < 1e-4 && aim == 0 { share = 0 }
        guard clock.isLocked, clock.beatSeconds > 0 else {
            advance(dt / Self.freeSeconds)
            return
        }
        var beats = Director.barBeats
        while Float(beats) * clock.beatSeconds < Self.leastSeconds { beats *= 2 }
        advance(dt / (Float(beats) * clock.beatSeconds))
        let off = (Float(clock.beats % beats) + clock.phase) / Float(beats) - phase
        advance((off - off.rounded()) * SongCues.share(dt, Self.phaseSeconds) * clock.confidence)
    }

    private mutating func advance(_ by: Float) {
        phase += by
        phase -= phase.rounded(.down)
    }

    /// Eases `direction`'s particles apart or together by the swell, the flow's strength by the
    /// `flowing` share of it.
    func apply(to direction: inout Direction, flowing: Float = 1) {
        guard share > 0 else { return }
        let together = max(-swell, 0)
        direction.ambience.settle *= pow(Self.settle, swell > 0 ? swell : Self.gather * swell)
        direction.ambience.separation *= pow(Self.part, swell)
        direction.ambience.bank *= pow(Self.bank, swell)
        direction.ambience.steer *= pow(Self.steer, together * together)
        direction.shapeOrganic.a.z *= pow(Self.loosen, swell)
        direction.flowStrength = MomentAnswer.scaled(
            direction.flowStrength, pow(Self.flow, swell * flowing), in: .flowStrength)
    }
}

extension Director {
    /// Steps the breath from close in on `direction`, `gridded` with the map playing. A wobble
    /// stretch keeps the flow's strength (`PulseAnswer`). Out of line, so `stepAnswers`' frame
    /// stays small.
    @inline(never) mutating func stepNearBreath(
        _ direction: inout Direction, gridded: Bool, _ base: TuningValues, _ dt: Float
    ) {
        let lever = base.float(.nearBreath)
        guard lever > 0 || nearBreath.share > 0 else { return }
        let organic = direction.shapeOrganic
        let sphere = FlockSpace.sphereRadius
        let form = organic.formRadius(sphereRadius: sphere)
        let radius = sphere + (form - sphere) * min(max(organic.follow, 0), 1)
        let distance = CameraFraming.distance(of: direction, base: base) / max(radius, 1e-3)
        let music = gridded ? TrackCharacter.smooth(intensity.value, Self.breathMusic) : 1
        let open = 1 - min(max(heldShare(direction), 0), 1)
        let calm = TrackCharacter.smooth(shown.calm, Ambience.calmRange)
        let breathes = !isIdle && !heardKick.hearing
        nearBreath.step(
            aim: breathes ? lever * NearBreath.closeness(distance) * music * open * calm : 0,
            clock: clock, dt: dt)
        nearBreath.apply(to: &direction, flowing: 1 - min(pulseAnswer.share, 1))
    }
}
