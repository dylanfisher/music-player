import Analysis

/// When the kick's wave starts and how big it is (ADR 0286). It starts on each kick the drums
/// tracker hears, wherever it falls in the bar, so an off-beat kick shows and a snare doesn't.
/// The tracker is only a hint (its kick confidence is capped), so a kick counts only with a
/// low onset within `agreeSeconds` of it. Where the tracker has heard no kick for
/// `silentBeats`, the wave follows the grid pulse the rest of the beat levers follow.
struct KickWave {
    /// A tracker kick and a low onset this close are one kick.
    static let agreeSeconds: Float = 0.03
    /// A kick within this of the last is the same one read again: a frame with no new samples
    /// still holds the last call's hits. The tracker's own wait between kicks.
    static let refractorySeconds = Float(DrumTracker.refractorySeconds)
    /// After this many beats with no kick heard, the tracker is unsure and the grid pulse leads.
    static let silentBeats: Float = 2

    private var sinceKick = Float.infinity
    private var sinceLow = Float.infinity
    /// How long a tracker kick has waited for its low onset, nil with none waiting.
    private var waiting: Float?

    /// One step's hearing: the drums' hits, whether a low onset rose, whether the grid pulse
    /// fired (a beat of the locked clock with a kick heard, or unlocked the low onset itself).
    struct Moment {
        var drums: DrumReading
        var lowRose: Bool
        var gridPulse: Bool
        var beatSeconds: Float
        var dt: Float
    }

    /// Whether a wave starts this step.
    mutating func step(_ moment: Moment) -> Bool {
        if moment.dt > 0 {
            sinceKick += moment.dt
            sinceLow += moment.dt
            waiting = waiting.map { $0 + moment.dt }
        }
        if moment.lowRose { sinceLow = 0 }
        let drums = moment.drums
        if drums.kick > 0, drums.kickConfidence >= DrumReading.heard,
            sinceKick >= Self.refractorySeconds, waiting == nil
        {
            waiting = 0
        }
        if let waited = waiting {
            if sinceLow <= Self.agreeSeconds {
                waiting = nil
                sinceKick = 0
                return true
            }
            if waited > Self.agreeSeconds { waiting = nil }
        }
        return moment.gridPulse && sinceKick > Self.silentBeats * moment.beatSeconds
    }

    /// The size of a wave: the panel's `strength` times the director's `kick`, which follows
    /// the drive and the hardness and is small on calm music, given way to what holds the
    /// flock, `giveWay` 0 to 1, and at most 1.
    static func size(strength: Float, kick: Float, giveWay: Float) -> Float {
        min(strength * kick * (1 - min(max(giveWay, 0), 1)), 1)
    }
}

extension Director {
    /// The kick's wave on `direction`, after every stage that can hold the flock: none within
    /// `CameraCuts.afterBurstBeats` of a burst or comet (rule 8), and given way to a takeover,
    /// a macro-event, a field or a drop's move as the lead-in is.
    mutating func stepKickWave(
        _ direction: inout Direction, features: LiveFeatures, lowRose: Bool, gridPulse: Bool,
        beat: Float, dt: Float, base: TuningValues
    ) {
        let fires = kickWave.step(
            KickWave.Moment(
                drums: features.isTapped ? features.drums : .none, lowRose: lowRose,
                gridPulse: gridPulse, beatSeconds: beat, dt: dt))
        let giveWay = max(
            direction.look.shape.takeover, direction.macro.weight, direction.field.weight,
            dropMoves.closing)
        let size = KickWave.size(
            strength: base.float(.kickWave), kick: direction.kick, giveWay: giveWay)
        direction.kickWaveStrength = size
        let calmed =
            direction.burst > 0 || direction.comet > 0
            || sinceBurst < CameraCuts.afterBurstBeats * beat
        direction.kickWave = fires && !calmed ? size : 0
    }
}
