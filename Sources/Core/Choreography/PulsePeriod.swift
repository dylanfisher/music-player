import Foundation

/// The pulse's period (ADR 0429): how many beats the background pulse takes, one of `beats`,
/// a directed value drawn with each look from a stream of its own and shown from the first
/// beat that starts both it and the period before. The background pulse is what throbs with
/// the beat clock and answers no hit: the breath's swell (ADR 0357) and the director's low
/// pulse on the grid where no kick is heard (ADR 0286), which the light pump, the low orb's
/// onset, the thump and the camera's punch follow; and, where kicks are heard, the light pump
/// alone, since the whole frame brightening is no answer to a place. The kick's wave and the
/// heard kick's pushes stay on every kick.
///
/// The draw leans slow: most looks a bar or longer, calm music 4 to 8 bars, and one beat
/// likely only on hard music played hard. Its phase is the clock's count, which the map's grid
/// keeps on the bar line, so a pulse every 8 bars lands on a downbeat. The longer the period,
/// the shallower and slower each pulse (`depth`, `pulseSeconds`), so the swing a second only
/// falls. Pulse Period scales the draw, and at 0 holds it at a beat, as before.
struct PulsePeriod {
    /// The periods a look may draw, in beats.
    static let beats = [1, 2, 4, 8, 16, 32]
    /// The draw's weights for each of `beats`, on the calmest music, on music in between and
    /// on the hardest played hard; a look's weights are a mix of the three (`weights`).
    static let calmWeights: [Float] = [0.03, 0.05, 0.12, 0.20, 0.32, 0.28]
    static let middleWeights: [Float] = [0.10, 0.15, 0.30, 0.25, 0.15, 0.05]
    static let drivingWeights: [Float] = [0.35, 0.15, 0.25, 0.15, 0.07, 0.03]
    /// A pulse over `n` times its floor's beats is `n` to the minus this as deep, and its low
    /// pulse fades `n` to this as slowly: 8 times the beats, half the depth.
    static let depthPower: Float = 1.0 / 3
    /// The period's own stream, apart from the director's, so drawing it moves no other pick.
    static let salt: UInt32 = 0x0429_B3A7

    /// What a step reads.
    struct Moment {
        /// The look's changes so far (`LookDirector.changes`): a new count draws a period.
        var changes: Int
        var seed: UInt32
        var calm: Float
        var hardness: Float
        /// The music's drive, 0 to 1 (`Director.drive`).
        var drive: Float
        /// Pulse Period.
        var lever: Float
        var locked: Bool
        var beats: Int
    }

    /// The breath's ease toward its target (`Director.stepBreath`), kept with the period it
    /// breathes over.
    var breathing = Director.Eased(0)
    /// The section's rhythm's shape of the pulse (`RhythmAnswer`), kept with the period too.
    var rhythm = RhythmAnswer()
    /// The look's draw, in beats, and the draw shown.
    private(set) var drawn = 1
    private(set) var shown = 1
    private var changes: Int?
    private var lastBeats: Int?
    /// The period the low pulse and the light pump follow, `shown` scaled by Pulse Period.
    private(set) var period = 1
    /// How fast the director's low pulse fades since it last fired: slower after a pulse over
    /// a longer period.
    private(set) var pulseSeconds = Director.beatKickSeconds
    /// The share of the light pump the last heard kick keeps: whole on the period's downbeat,
    /// as deep as the period allows, and none between.
    private(set) var pumpGate: Float = 1

    mutating func step(_ moment: Moment) {
        if moment.changes != changes {
            changes = moment.changes
            drawn = Self.draw(moment)
        }
        // Shown from a beat that starts both periods, where both swells are at rest.
        let began = lastBeats.map { moment.beats != $0 } ?? true
        lastBeats = moment.beats
        if drawn != shown, !moment.locked || began && moment.beats % max(drawn, shown) == 0 {
            shown = drawn
        }
        period = Self.scaled(shown, lever: moment.lever)
    }

    /// Whether the director's low pulse on the grid fires on the clock's beat `beats`: on one
    /// that starts a period. Sets the pulse's fade; its size is `depth(period)`.
    mutating func gridPulse(beats: Int) -> Bool {
        guard beats % period == 0 else { return false }
        pulseSeconds = Director.beatKickSeconds * Self.fade(period)
        return true
    }

    /// A kick heard at `beats` and `phase` of the clock: its light pump is whole within half a
    /// beat of a period's downbeat, as deep as the period allows, and gone between.
    mutating func heardKick(beats: Int, phase: Float) {
        let place = Float((beats % period + period) % period) + phase
        let near = place < 0.5 || place > Float(period) - 0.5
        pumpGate = near ? Self.depth(period) : 0
        pulseSeconds = Director.beatKickSeconds
    }

    /// The period the look of `moment` draws: from its own stream, the track's seed and the
    /// look's count, weighted by the music as the director reads it then.
    static func draw(_ moment: Moment) -> Int {
        var random = SeededRandom(
            seed: moment.seed ^ salt ^ UInt32(truncatingIfNeeded: moment.changes) &* 0x2545_F491)
        return pick(
            random.next(), calm: moment.calm,
            driving: driving(hardness: moment.hardness, calm: moment.calm, drive: moment.drive))
    }

    /// The weights of `beats` for music at `calm` and `driving` (`driving`), which together
    /// are at most 1: the middle weights, moved toward the calm ones by `calm` and toward the
    /// driving ones by `driving`.
    static func weights(calm: Float, driving: Float) -> [Float] {
        let c = min(max(calm, 0), 1)
        let d = min(max(driving, 0), 1 - c)
        return beats.indices.map { index in
            (1 - c - d) * middleWeights[index] + c * calmWeights[index] + d
                * drivingWeights[index]
        }
    }

    /// How hard the music is played: its hardness out of calm, times the drive.
    static func driving(hardness: Float, calm: Float, drive: Float) -> Float {
        min(max(hardness * (1 - calm) * drive, 0), 1)
    }

    /// The period `draw`, 0 up to 1, picks from `weights(calm:driving:)`.
    static func pick(_ draw: Float, calm: Float, driving: Float) -> Int {
        let weights = weights(calm: calm, driving: driving)
        var left = draw * weights.reduce(0, +)
        for (index, weight) in weights.enumerated() {
            left -= weight
            if left < 0 { return beats[index] }
        }
        return beats[beats.count - 1]
    }

    /// `period` scaled by Pulse Period `lever`, to the nearest of `beats`; at 0 a beat.
    static func scaled(_ period: Int, lever: Float) -> Int {
        guard lever > 0 else { return 1 }
        let power = (log2(Float(period) * lever)).rounded()
        return 1 << Int(min(max(power, 0), Float(beats.count - 1)))
    }

    /// How deep a pulse over `period` beats is, against one over `floor`: 1 at the floor, half
    /// at 8 times it.
    static func depth(_ period: Int, floor: Int = 1) -> Float {
        pow(Float(max(period, floor)) / Float(max(floor, 1)), -depthPower)
    }

    /// How much slower a pulse over `period` beats fades than one a beat.
    static func fade(_ period: Int) -> Float { pow(Float(max(period, 1)), depthPower) }
}

extension Director {
    /// The pulse's period for this step (ADR 0429), from the look's changes and the music as
    /// the director reads it now. Out of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepPulsePeriod(base: TuningValues) {
        pulsePeriod.step(
            PulsePeriod.Moment(
                changes: looks.changes, seed: trackSeed, calm: shown.calm,
                hardness: shown.hardness, drive: drive, lever: base.float(.pulsePeriod),
                locked: clock.isLocked && !isIdle, beats: clock.beats))
    }
}
