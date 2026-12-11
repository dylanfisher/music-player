import Foundation

/// The drums' pattern on the beat at one hop (ADR 0261).
package struct PatternReading: Sendable, Equatable {
    /// The longest of 4, 8 and 16 beats over which the hits' accents repeat and differ from
    /// the shorter cycle's, trusted after three of its cycles; 0 for none.
    package var cycleBeats: Int
    /// The hits' strength the pattern expects at this sixteenth over the cycle's mean.
    package var accent: Float
    package var confidence: Float
    /// A kick on at least 6 of the last 8 beats.
    package var fourOnTheFloor: Bool
    /// How sure four on the floor is: the mean confidence of the kicks on those beats, so
    /// at most `DrumTracker.kickTrust`; 0 when it isn't four on the floor.
    package var fourOnTheFloorConfidence: Float
    /// The share of the last 8 beats with a kick on them.
    package var kickedShare: Float
    /// The kick came in as four on the floor at this hop.
    package var kickEntered: Bool

    package static let none = PatternReading(
        cycleBeats: 0, accent: 0, confidence: 0, fourOnTheFloor: false,
        fourOnTheFloorConfidence: 0, kickedShare: 0, kickEntered: false)
}

/// The accent pattern and four on the floor, from the drums' hits on the beat (ADR 0261):
/// the hits' strengths folded by sixteenth modulo 4, 8 and 16 beats, each fold's sixteenths
/// eased toward what each new cycle brings. An 8-beat cycle counts when its halves differ,
/// and 16 when its halves do, so a pattern that is the same every 4 beats is 4. A kick
/// within an eighth of a beat on 6 of the last 8 beats is four on the floor, as sure as those
/// kicks were. Values in, values out; its folds are made once.
struct DrumPattern {
    static let cycles = [4, 8, 16]
    static let stepsPerBeat = 4
    static let trustedCycles = 3
    /// How much of a new cycle's sixteenth the fold takes.
    static let follow: Float = 0.4
    /// How far, as a share of the fold's mean, its halves must differ for the longer cycle,
    /// and the plain bar's sixteenths spread for any pattern; the confidence is whole at
    /// twice it.
    static let differ: Float = 0.25
    /// A kick this near a beat, in beats, is on it; 6 of 8 beats so is four on the floor.
    static let onBeat = 0.125
    static let kickedBeats = 6
    static let kickWindow = 8
    /// A sixteenth is folded this many sixteenths after it, once a snare or a hat reported
    /// late has had time to land in it.
    static let holdSteps = 2

    private var folds: [[Float]] = cycles.map {
        [Float](repeating: 0, count: $0 * stepsPerBeat)
    }
    private var steps = 0
    private var lastStep: Int?
    /// The hits' strengths of the sixteenths not yet folded, by sixteenth modulo 4, and the
    /// last sixteenth folded.
    private var pending = SIMD4<Float>.zero
    private var folded: Int?
    private var lastKickBeat = -Double.infinity
    private var lastKickConfidence: Float = 0
    /// The confidence of the kick on each of the last `kickWindow` beats, newest first, 0 for
    /// none.
    private var kickConfidences = SIMD8<Float>.zero
    private var decidedBeat: Int?
    private var kicked: UInt8 = 0
    private var beatsHeard = 0
    private var reading = PatternReading.none

    init() {}

    /// Hears one hop's `drums` at `beat`; with no beat there is no pattern.
    mutating func advance(drums: DrumReading, beat: BeatTime?) -> PatternReading {
        guard let beat else {
            // Started over once, not on every beatless hop: a fresh pattern makes its folds.
            if steps > 0 || lastStep != nil { self = DrumPattern() }
            return .none
        }
        reading.kickEntered = false
        let step = Int((beat.beat * Double(Self.stepsPerBeat)).rounded())
        if let lastStep, step < lastStep || step - lastStep > 4 * Self.stepsPerBeat {
            self = DrumPattern()
        }
        lastStep = step
        let ready = step - Self.holdSteps
        if folded == nil { folded = ready }
        while let last = folded, last < ready {
            let next = last + 1
            fold(next, pending[next & 3])
            pending[next & 3] = 0
            folded = next
        }
        hold(drums.kick, late: 0, at: beat)
        hold(drums.snare, late: drums.snareLateSeconds, at: beat)
        hold(drums.hat, late: drums.hatLateSeconds, at: beat)
        if drums.kick > 0 {
            lastKickBeat = beat.beat
            lastKickConfidence = drums.kickConfidence
        }
        decideBeats(beat.beat)
        accent(step)
        return reading
    }

    /// Keeps a hit's `strength` for the sixteenth it struck in, `late` seconds before `beat`.
    private mutating func hold(_ strength: Float, late: Float, at beat: BeatTime) {
        guard strength > 0, let folded else { return }
        let struck = beat.beat - Double(late) / beat.beatSeconds
        let step = Int((struck * Double(Self.stepsPerBeat)).rounded())
        if step > folded { pending[step & 3] += strength }
    }

    private mutating func fold(_ step: Int, _ strength: Float) {
        for index in folds.indices {
            let count = folds[index].count
            let slot = ((step % count) + count) % count
            let first = steps < count
            folds[index][slot] += (strength - folds[index][slot]) * (first ? 1 : Self.follow)
        }
        steps += 1
    }

    /// Once a beat is an eighth behind, whether a kick landed on it.
    private mutating func decideBeats(_ now: Double) {
        let due = Int((now - Self.onBeat).rounded(.down))
        if decidedBeat == nil { decidedBeat = due }
        while let decided = decidedBeat, decided < due {
            let beat = decided + 1
            let hit = abs(lastKickBeat - Double(beat)) <= Self.onBeat
            kicked = kicked << 1 | (hit ? 1 : 0)
            kickConfidences = SIMD8(
                hit ? lastKickConfidence : 0, kickConfidences[0], kickConfidences[1],
                kickConfidences[2], kickConfidences[3], kickConfidences[4], kickConfidences[5],
                kickConfidences[6])
            beatsHeard += 1
            decidedBeat = beat
            let share = Float(kicked.nonzeroBitCount) / Float(Self.kickWindow)
            let four = beatsHeard >= Self.kickWindow && kicked.nonzeroBitCount >= Self.kickedBeats
            if four && !reading.fourOnTheFloor { reading.kickEntered = true }
            reading.fourOnTheFloor = four
            reading.fourOnTheFloorConfidence =
                four ? kickConfidences.sum() / Float(kicked.nonzeroBitCount) : 0
            reading.kickedShare = share
        }
    }

    /// The longest trusted cycle whose halves differ, and its accent at `step`.
    private mutating func accent(_ step: Int) {
        reading.cycleBeats = 0
        reading.accent = 0
        reading.confidence = 0
        for (index, beats) in Self.cycles.enumerated().reversed() {
            let fold = folds[index]
            guard steps >= Self.trustedCycles * fold.count else { continue }
            let mean = fold.reduce(0, +) / Float(fold.count)
            guard mean > 0 else { continue }
            var spread: Float = 0
            if beats == Self.cycles[0] {
                for value in fold { spread += abs(value - mean) }
            } else {
                let half = fold.count / 2
                for slot in 0..<half { spread += abs(fold[slot] - fold[slot + half]) }
                spread *= 2
            }
            spread /= Float(fold.count) * mean
            guard spread >= Self.differ else { continue }
            let slot = ((step % fold.count) + fold.count) % fold.count
            reading.cycleBeats = beats
            reading.accent = fold[slot] / mean
            reading.confidence = smoothstep(Self.differ, 2 * Self.differ, spread)
            return
        }
    }
}
