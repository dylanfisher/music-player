/// The beats after a drop's burst (ADR 0413), where the bass pushes harder: from the burst a
/// share holds the drop's size for `holdBeats`, then falls to 0 by `beats`, smooth at both
/// ends (rule 4). It holds a floor under the director's kick (`kick`) and lifts the kick's
/// forces by up to `forceLift` (`lift`); and while no other burst has come since, the kick's wave comes back `waveBeats`
/// after it, not `CameraCuts.afterBurstBeats`. Only a drop's burst starts it: an entrance's or
/// a macro-event's is no drop. A bass return starts a lighter lift of its own (`bassReturn`,
/// ADR 0437), and the floor and the lift follow whichever share is larger.
struct AfterDrop {
    static let beats: Float = 16
    /// The beats the share holds whole: a drop's macro-event (a condense to a sphere) often
    /// holds the flock, and the kick's wave with it, for the first 8, so a share falling from
    /// the burst would be half gone by the first wave.
    static let holdBeats: Float = 8
    /// The most the kick's pushes are lifted, as a share of themselves, at the drop's burst.
    static let forceLift: Float = 0.5
    /// The beats after a drop's burst the kick's wave stays out. The snare's twist and the
    /// hat's sparkle keep `CameraCuts.afterBurstBeats`.
    static let waveBeats: Float = 2
    /// The forces the lift scales: the kick's wave, the thump and the kick group's shocks.
    static let lifted: [Tune] = [.kickWavePush, .thumpPush, .shockKick]

    /// The drop's size where drops matter, 0 to 1.
    private(set) var size: Float = 0
    private(set) var beatsSince = Float.infinity
    /// Whether the last burst was a drop's.
    private(set) var lastBurstWasDrop = false
    var bassReturn = BassReturnLift()

    /// A burst: a drop's, of `drop` where drops matter, or another, nil.
    mutating func burst(_ drop: Float?) {
        lastBurstWasDrop = drop != nil
        guard let drop else { return }
        size = drop
        beatsSince = 0
    }

    mutating func step(dt: Float, beat: Float) {
        if dt > 0 { beatsSince += dt / beat }
        bassReturn.step(dt: dt, beat: beat)
    }

    /// The drop's size, whole for `holdBeats`, then falling to 0 by `beats`.
    var share: Float {
        size * (1 - TrackCharacter.smooth(beatsSince, Self.holdBeats...Self.beats))
    }

    /// The floor under the director's kick.
    var kick: Float { max(share, bassReturn.share) }

    /// The factor on the kick's forces.
    var lift: Float { 1 + Self.forceLift * kick }

    /// The beats after the last burst the kick's wave stays out.
    var waveCalmBeats: Float { lastBurstWasDrop ? Self.waveBeats : CameraCuts.afterBurstBeats }
}

extension Director {
    /// Lifts the kick's forces on `direction` by `afterDrop`'s share. `Direction.value(of:)`
    /// holds each in its range.
    func liftAfterDrop(_ direction: inout Direction) {
        for tune in AfterDrop.lifted { direction.orchestrated[tune] *= afterDrop.lift }
    }
}
