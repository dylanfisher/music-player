import Foundation

/// Where the beat is: the beats counted, with the fraction through the current one, and a
/// beat's length (ADR 0261). Live from the beat clock, offline from the beat grid.
package struct BeatTime: Sendable, Equatable {
    var beat: Double
    var beatSeconds: Double

    package init(beat: Double, beatSeconds: Double) {
        self.beat = beat
        self.beatSeconds = beatSeconds
    }
}

/// The riff's two numbers at one hop (ADR 0261): how long its figure is, and how often the
/// figure changes, in beats, each with its confidence.
package struct RiffReading: Sendable, Equatable {
    /// The figure's length in beats, 0 with none: the shortest of 1, 2, 3, 4, 6, 8 and 16 at
    /// which the music matches itself.
    package var figureBeats: Float
    package var figureConfidence: Float
    /// How often the figure changes, in beats, longer than the figure; 0 for no steady change.
    package var changeBeats: Float
    package var changeConfidence: Float
    /// The figure changed at this hop's step.
    package var changed: Bool
    /// A new melody note began at this hop's step: with no beat, what seeds the clock.
    package var onset: Bool
    /// With no beat, it counts in `RiffTracker.secondsBeat`s.
    package var inSeconds: Bool

    package static let none = RiffReading(
        figureBeats: 0, figureConfidence: 0, changeBeats: 0, changeConfidence: 0, changed: false,
        onset: false, inSeconds: false)
}

/// The riff (ADR 0261): a ring of sixteenth-note steps of the melody's pitch and the chroma
/// over 64 beats, compared with itself at 1, 2, 3, 4, 6, 8 and 16 beats, as REPET finds a
/// repeating period. The figure is the shortest lag at which the steps match; where they stop
/// matching at that lag the figure changed, and the longest lag that most changes keep to is
/// how often it changes. Each is trusted only after three of its cycles. With no beat it
/// counts in half seconds. Values in, values out; its ring is made once.
struct RiffTracker {
    static let stepsPerBeat = 4
    static let lagBeats = [1, 2, 3, 4, 6, 8, 16]
    /// How many beats it compares over, and how many more the ring keeps for the longest lag.
    static let windowBeats = 64
    static let ringSteps = (windowBeats + 16) * stepsPerBeat
    /// With no beat, a beat is half a second: 120 BPM.
    static let secondsBeat = 0.5
    static let trustedCycles = 3
    /// The steps' mean match at the figure's lag from which its confidence rises, and where
    /// it is whole; and how different neighboring steps must be for a figure, not a drone.
    static let figureMatch: ClosedRange<Float> = 0.6...0.8
    /// How far the figure's lag stands over the match half a beat off, where its confidence
    /// starts and where it is whole: every lag matches alike in one key under a held pad, so
    /// only a lag that stands out is a figure (as REPET takes the beat spectrum's peak).
    static let standing: ClosedRange<Float> = 0.1...0.25
    /// The lags half a beat off the beat's, in sixteenths: 0.5, 1.5 and 2.5 beats.
    static let offLagSteps = [2, 6, 10]
    /// The lags in steps whose matches are kept: the figure's search, centered, at each lag
    /// and half a beat off them, and the plain match at one step (the variety) and at each lag
    /// (where the steps stop matching).
    static let lagSteps = lagBeats.map { $0 * stepsPerBeat }
    static let centeredLags = lagSteps + offLagSteps
    static let plainLags = [1] + lagSteps
    /// The twelve pitch classes' lanes of a chroma.
    static let classes = SIMD16<Float>(repeating: 1).replacing(
        with: 0, where: SIMD16<Int32>(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15) .>= 12)
    static let variety: ClosedRange<Float> = 0.08...0.25
    /// The variety is of the last 8 beats.
    static let varietySteps = 8 * stepsPerBeat
    /// A step whose match at the figure's lag falls under this, after one over it, is a change.
    static let changeMatch: Float = 0.6
    /// The share of changes one period must keep to, within a step, to be how often.
    static let changeShare: Float = 0.7
    static let fewestChanges = 3
    /// A melody note this confident, and this far from the step before, is an onset.
    static let noteConfidence: Float = 0.3

    struct Step {
        var chroma = SIMD16<Float>.zero
        /// The chroma centered on its mean, which tells two notes of one key apart.
        var centered = SIMD16<Float>.zero
        var key: Float = 0
        var keyWeight: Float = 0
        var match: Float = 1
    }

    private var ring = [Step](repeating: Step(), count: ringSteps)
    /// Steps pushed since the start, the newest at `(filled - 1) % ringSteps`.
    private var filled = 0
    private var stepIndex: Int?
    private var current = Step()
    private var currentChroma = SIMD16<Float>.zero
    private var reading = RiffReading.none
    private var changeSteps = [Int](repeating: 0, count: windowBeats * stepsPerBeat)
    /// Each lag's mean match this step.
    private var lagMatches = [Float](repeating: 0, count: lagBeats.count)
    /// The match of each step with the one `lag` steps before it, made once when the step
    /// is pushed: at `lane * ringSteps + slot` of the newer step, a lane for each of
    /// `centeredLags` and `plainLags`. A step's pair never changes while both are in the ring.
    private var centeredMatches = [Float](
        repeating: 0, count: centeredLags.count * ringSteps)
    private var plainMatches = [Float](repeating: 0, count: plainLags.count * ringSteps)

    init() {}

    /// Hears one hop: the melody, the chroma (`LiveFeatures.pitchClasses`), the beat if
    /// there is one, and the seconds since the start.
    mutating func advance(
        melody: MelodyReading, chroma: SIMD16<Float>, beat: BeatTime?, seconds: Double
    ) -> RiffReading {
        let inSeconds = beat == nil
        let position = beat.map { $0.beat } ?? seconds / Self.secondsBeat
        let step = Int((position * Double(Self.stepsPerBeat)).rounded(.down))
        reading.changed = false
        reading.onset = false
        if let last = stepIndex, step != last {
            // A jump back, or of more than a few beats, is a seek or a new grid: start over.
            if step < last || step - last > 4 * Self.stepsPerBeat || inSeconds != reading.inSeconds
            {
                // What was heard before is gone, and so is what it read.
                filled = 0
                reading = .none
            } else {
                for _ in 0..<(step - last) { push() }
                evaluate()
            }
            current = Step()
            currentChroma = .zero
        }
        stepIndex = step
        reading.inSeconds = inSeconds
        currentChroma += chroma
        if melody.confidence > current.keyWeight {
            current.key = melody.key
            current.keyWeight = melody.confidence
        }
        return reading
    }

    private mutating func push() {
        var step = current
        let length = (currentChroma * currentChroma).sum().squareRoot()
        step.chroma = length > 0 ? currentChroma / length : .zero
        let centered = (currentChroma - (currentChroma * Self.classes).sum() / 12) * Self.classes
        let centeredLength = (centered * centered).sum().squareRoot()
        step.centered = centeredLength > 0 ? centered / centeredLength : .zero
        let previous = filled > 0 ? ring[(filled - 1) % Self.ringSteps] : nil
        if let previous, step.keyWeight >= Self.noteConfidence,
            previous.keyWeight < Self.noteConfidence || abs(step.key - previous.key) >= 0.5
        {
            reading.onset = true
        }
        let slot = filled % Self.ringSteps
        ring[slot] = step
        for (lane, lag) in Self.centeredLags.enumerated() where filled >= lag {
            centeredMatches[lane * Self.ringSteps + slot] = Self.match(
                step, ring[(filled - lag) % Self.ringSteps], centered: true)
        }
        for (lane, lag) in Self.plainLags.enumerated() where filled >= lag {
            plainMatches[lane * Self.ringSteps + slot] = Self.match(
                step, ring[(filled - lag) % Self.ringSteps])
        }
        filled += 1
    }

    /// How alike two steps are, 0 to 1: their chroma's cosine, and with both melodies
    /// confident, mostly whether they are one note, since the chroma, smoothed over a few
    /// tenths of a second, hears a figure's notes together.
    /// `centered`, the figure's search, matches the centered chromas, so two steps of one key
    /// differ by their notes; a change is heard on the plain ones.
    static func match(_ a: Step, _ b: Step, centered: Bool = false) -> Float {
        let chroma = centered ? (a.centered * b.centered).sum() : (a.chroma * b.chroma).sum()
        guard a.keyWeight >= noteConfidence, b.keyWeight >= noteConfidence else { return chroma }
        return 0.25 * chroma + (abs(a.key - b.key) < 0.5 ? 0.75 : 0)
    }

    /// The kept match of the step `back` steps before the newest, in `lane` of `matches`.
    private func kept(_ matches: [Float], _ lane: Int, _ back: Int) -> Float {
        matches[lane * Self.ringSteps + (filled - 1 - back) % Self.ringSteps]
    }

    /// The mean of the last `count` steps' kept matches in `lane` of `matches`, added newest
    /// first.
    private func meanMatch(_ matches: [Float], lane: Int, count: Int) -> Float {
        var sum: Float = 0
        for back in 0..<count {
            sum += kept(matches, lane, back)
        }
        return sum / Float(count)
    }

    private mutating func evaluate() {
        let window = Self.windowBeats * Self.stepsPerBeat
        var trusted = 0
        for (index, beats) in Self.lagBeats.enumerated() {
            let lag = beats * Self.stepsPerBeat
            guard filled >= Self.trustedCycles * lag + 1 else { break }
            lagMatches[index] = meanMatch(
                centeredMatches, lane: index, count: min(filled - lag, window))
            trusted += 1
        }
        // The baseline: the match half a beat off the beat's lags, where a figure on the beat
        // doesn't line up and a held sound or one key's notes still do.
        var baseline: Float = 0
        var offCount = 0
        for (offIndex, lag) in Self.offLagSteps.enumerated()
        where filled >= Self.trustedCycles * lag + 1 {
            baseline += meanMatch(
                centeredMatches, lane: Self.lagBeats.count + offIndex,
                count: min(filled - lag, window))
            offCount += 1
        }
        baseline /= Float(max(offCount, 1))
        // The shortest lag that matches, stands over the baseline, and matches better than
        // each shorter lag it is a multiple of.
        var figure: Int?
        var figureMatch: Float = 0
        var figureStanding: Float = 0
        for index in 0..<(offCount > 0 ? trusted : 0) {
            let value = lagMatches[index]
            let beats = Self.lagBeats[index]
            guard value >= Self.figureMatch.lowerBound,
                value - baseline >= Self.standing.lowerBound,
                (0..<index).allSatisfy({
                    beats % Self.lagBeats[$0] != 0 || lagMatches[$0] < value
                })
            else { continue }
            figure = beats
            figureMatch = value
            figureStanding = value - baseline
            break
        }
        guard let figure else {
            let inSeconds = reading.inSeconds
            reading = .none
            reading.inSeconds = inSeconds
            return
        }
        let lag = figure * Self.stepsPerBeat
        let count = min(filled - lag, window)
        let variety =
            1 - meanMatch(plainMatches, lane: 0, count: min(filled - 1, Self.varietySteps))
        reading.figureBeats = Float(figure)
        reading.figureConfidence =
            smoothstep(Self.figureMatch.lowerBound, Self.figureMatch.upperBound, figureMatch)
            * smoothstep(Self.standing.lowerBound, Self.standing.upperBound, figureStanding)
            * smoothstep(Self.variety.lowerBound, Self.variety.upperBound, variety)
        // Where the steps stop matching at the figure's lag, oldest first, as steps from the
        // window's start.
        let lane = 1 + Self.lagBeats.firstIndex(of: figure)!
        var changes = 0
        var wasMatched = true
        for back in stride(from: count - 1, through: 0, by: -1) {
            let matched = kept(plainMatches, lane, back) >= Self.changeMatch
            if wasMatched && !matched {
                changeSteps[changes] = count - 1 - back
                changes += 1
            }
            wasMatched = matched
        }
        let newest = kept(plainMatches, lane, 0) < Self.changeMatch
        let before = count > 1 && kept(plainMatches, lane, 1) >= Self.changeMatch
        reading.changed = newest && before && reading.figureConfidence > 0
        reading.changeBeats = 0
        reading.changeConfidence = 0
        guard changes >= Self.fewestChanges else { return }
        for beats in Self.lagBeats.reversed() where beats > figure && beats % figure == 0 {
            let period = beats * Self.stepsPerBeat
            guard count >= Self.trustedCycles * period else { continue }
            var best: Float = 0
            for phase in 0..<period {
                var kept = 0
                for index in 0..<changes {
                    let offset = (changeSteps[index] - phase + period) % period
                    if offset <= 1 || offset >= period - 1 { kept += 1 }
                }
                best = max(best, Float(kept) / Float(changes))
            }
            if best >= Self.changeShare {
                reading.changeBeats = Float(beats)
                reading.changeConfidence = best * reading.figureConfidence
                return
            }
        }
    }
}
