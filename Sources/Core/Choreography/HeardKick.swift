import Analysis

/// Whether a kick sounded this step, as the drums tracker hears it (ADR 0286): the one source
/// the kick wave and the kick-keyed beat levers (the light pump, the camera punch and the
/// thump, through the director's low pulse) answer. While the tracker hears kicks, a kick
/// counts wherever it falls in the bar, so an off-beat kick shows and a snare on the beat
/// doesn't. The tracker is only a hint (its kick confidence is capped), so a kick counts only
/// with a low onset within `agreeSeconds` of it. Where it has heard no kick for `silentBeats`,
/// the grid pulse leads, as it did before.
struct HeardKick {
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

    /// One step's hearing: the drums' hits and whether a low onset rose.
    struct Moment {
        var drums: DrumReading
        var lowRose: Bool
        var beatSeconds: Float
        var dt: Float
    }

    /// What a step heard: whether a kick sounded now, and whether kicks are being heard at all
    /// (one within `silentBeats`).
    struct Heard {
        var now: Bool
        var hearing: Bool

        /// Whether a kick-keyed answer fires: the heard kick while kicks are heard, else the
        /// grid pulse (a beat of the locked clock with a kick heard, or unlocked the low onset
        /// itself).
        func fires(gridPulse: Bool) -> Bool { hearing ? now : gridPulse }
    }

    mutating func step(_ moment: Moment) -> Heard {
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
        var now = false
        if let waited = waiting {
            if sinceLow <= Self.agreeSeconds {
                waiting = nil
                sinceKick = 0
                now = true
            } else if waited > Self.agreeSeconds {
                waiting = nil
            }
        }
        return Heard(now: now, hearing: sinceKick <= Self.silentBeats * moment.beatSeconds)
    }
}

/// The size of a kick's wave (ADR 0286).
enum KickWave {
    /// The panel's `strength` times the director's `kick`, which follows the drive and the
    /// hardness and is small on calm music, given way to what holds the flock, `giveWay` 0 to
    /// 1, and at most 1.
    static func size(strength: Float, kick: Float, giveWay: Float) -> Float {
        min(strength * kick * (1 - min(max(giveWay, 0), 1)), 1)
    }
}

extension Director {
    /// The heard kick, and the director's low pulse on `direction` from it: while kicks are
    /// heard, the pulse fires on each heard kick and on nothing else; otherwise it is the grid
    /// pulse on `kicked` beats with the clock locked, and the low onset itself unlocked, as
    /// before. Returns whether the kick's wave may start. Out of line, so `step`'s frame
    /// stays small.
    @inline(never)
    mutating func stepPulse(
        _ direction: inout Direction, features: LiveFeatures, lowRose: Bool, kicked: Bool,
        beat: Float, dt: Float
    ) -> Bool {
        let heard = heardKick.step(
            HeardKick.Moment(
                drums: features.isTapped ? features.drums : .none, lowRose: lowRose,
                beatSeconds: beat, dt: dt))
        let locked = clock.isLocked && !isIdle
        if heard.hearing {
            if heard.now { beatKick = 1 }
            direction.lowOnset = beatKick
        } else {
            if kicked { beatKick = 1 }
            if locked { direction.lowOnset = beatKick }
        }
        return heard.fires(gridPulse: locked ? kicked : lowRose)
    }

    /// The kick's wave on `direction`, after every stage that can hold the flock: none within
    /// `CameraCuts.afterBurstBeats` of a burst or comet (rule 8), and given way to a takeover,
    /// a macro-event, a field or a drop's move as the lead-in is.
    @inline(never)
    mutating func stepKickWave(
        _ direction: inout Direction, fires: Bool, beat: Float, base: TuningValues
    ) {
        let giveWay = max(
            direction.look.shape.takeover, direction.macro.weight, direction.field.weight,
            dropMoves.closing)
        let size = KickWave.size(
            strength: base.float(.kickWave), kick: direction.kick, giveWay: giveWay)
        let calmed =
            direction.burst > 0 || direction.comet > 0
            || sinceBurst < CameraCuts.afterBurstBeats * beat
        direction.kickWave = fires && !calmed ? size : 0
    }
}
