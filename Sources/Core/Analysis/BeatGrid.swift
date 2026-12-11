import Foundation
import StrictKeys

/// A steady beat over part of a song: `count` beats `beatSeconds` apart from `firstSeconds`,
/// fitted to the low onsets of the whole track (ADR 0249). One tempo for the track, as dance
/// music has; music whose beat drifts or changes fits badly and gets no grid.
package struct BeatGrid: Sendable, Equatable, Codable {
    /// The tempos a beat can be, as `BeatClock` folds them: 70 to 180 BPM.
    package static let shortestBeat = 60.0 / 180
    package static let longestBeat = 60.0 / 70
    /// How near, in beats, an onset lands to the grid to be on a beat, and to a quarter of one
    /// to be on a part of it, as `BeatClock` counts them.
    package static let matchShare = 0.12
    package static let partShare = 0.04
    /// The share of onsets that land on a beat or a part of one by chance.
    static let chanceShare = 2 * matchShare + 3 * 2 * partShare
    /// Under this confidence, or with fewer onsets on the beat, there is no grid.
    static let minimumConfidence: Float = 0.3
    static let minimumOnBeat = 16
    /// The windows the tempo is first judged in, short enough that a tempo a step off doesn't
    /// drift off the beat within one, and how far apart they start.
    static let windowSeconds = 8.0
    static let windowStepSeconds = 4.0
    static let tempoStepBPM = 0.25
    /// A faster tempo whose windows score this share of the best, and whose added beats (the
    /// ones between the best's) hold peaks (`addedShare` as many as the best's own beats, at least `addedStrength` as
    /// strong), is the beat, and the best its half: a bass note between kicks fills the
    /// double's beats, but a kick is not what it is.
    static let fasterShare = 0.85
    static let addedStrength: Float = 0.6
    static let addedShare = 0.85
    /// A grid at half the best tempo that scores this share of it, as one with notes between
    /// its beats does, is the beat unless those notes are as strong as its own.
    static let slowerShare = 0.6
    /// Dance music sits in this range, so a tempo outside it gives way to its half or double
    /// inside it when that scores this share of it.
    static let usualBPM = 90.0...140.0
    static let usualShare = 0.9
    /// A window that fixes the phase has at least this many peaks.
    static let anchorPeaks = 8
    /// A peak of the low flux that can be a beat: at least the flux of a fifth of the scale's
    /// rise in one band, as an onset needs, and this many times the mean flux over
    /// `meanSeconds` on either side.
    static let leastPeakFlux = LiveAnalyzer.minimumFlux
    static let peakOverMean: Float = 2
    static let meanSeconds = 4.0

    package var firstSeconds: Double
    package var beatSeconds: Double
    package var count: Int
    /// From 0 for onsets that land on the grid no more often than by chance to 1 for all of them.
    package var confidence: Float

    package var bpm: Double { 60 / beatSeconds }

    package func seconds(ofBeat index: Int) -> Double { firstSeconds + Double(index) * beatSeconds }

    /// The grid without its beats after `seconds`; nil when none is left.
    func ending(by seconds: Double) -> BeatGrid? {
        var grid = self
        grid.count = min(count, Int(((seconds - firstSeconds) / beatSeconds).rounded(.down)) + 1)
        return grid.count > 0 ? grid : nil
    }

    /// The beat nearest `seconds`, within the grid.
    package func nearestBeat(to seconds: Double) -> Int {
        min(max(Int(((seconds - firstSeconds) / beatSeconds).rounded()), 0), count - 1)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case firstSeconds, beatSeconds, count, confidence
    }

    init(firstSeconds: Double, beatSeconds: Double, count: Int, confidence: Float) {
        self.firstSeconds = firstSeconds
        self.beatSeconds = beatSeconds
        self.count = count
        self.confidence = confidence
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        firstSeconds = try container.decode(Double.self, forKey: .firstSeconds)
        beatSeconds = try container.decode(Double.self, forKey: .beatSeconds)
        count = try container.decode(Int.self, forKey: .count)
        confidence = try container.decode(Float.self, forKey: .confidence)
        guard firstSeconds.isFinite, firstSeconds >= 0,
            beatSeconds >= Self.shortestBeat * 0.9, beatSeconds <= Self.longestBeat * 1.1,
            count >= 2, (0...1).contains(confidence)
        else { throw invalidMap(decoder, "a beat grid out of range") }
    }

    /// The grid of the low bands' flux, one value a hop `hopSeconds` apart from `firstSeconds`,
    /// or nil when it keeps no steady beat. Its beats are the flux's peaks: each the largest
    /// within half the shortest beat, at least `leastPeakFlux` and `peakOverMean` times the
    /// mean around it. The live onsets don't serve: under a hard kick a bass line or rumble
    /// fires them between the beats, and the threshold they adapt to can miss the kick itself.
    static func find(lowFlux flux: [Float], firstSeconds: Double, hopSeconds: Double)
        -> BeatGrid?
    {
        let reach = max(1, Int(shortestBeat / 2 / hopSeconds))
        let meanReach = Int(meanSeconds / hopSeconds)
        let means = centeredMean(flux, radius: meanReach)
        var peaks: [Double] = []
        var strengths: [Float] = []
        for index in flux.indices where flux[index] >= leastPeakFlux {
            guard flux[index] >= peakOverMean * means[index] else { continue }
            let window = max(0, index - reach)...min(flux.count - 1, index + reach)
            // The first of equal values wins, so a flat top is one peak.
            if window.allSatisfy({
                flux[$0] < flux[index] || (flux[$0] == flux[index] && $0 >= index)
            }) {
                peaks.append(firstSeconds + Double(index) * hopSeconds)
                strengths.append(flux[index])
            }
        }
        guard peaks.count >= minimumOnBeat, let beat = tempo(of: peaks, strengths: strengths) else {
            return nil
        }
        return fitted(peaks, beatSeconds: beat.seconds, anchor: beat.anchor)
    }

    /// The beat length whose grid the most windows' onsets fill, and an onset on its beat.
    private static func tempo(of onsets: [Double], strengths: [Float]) -> (
        seconds: Double, anchor: Double
    )? {
        let candidates = stride(from: 70.0, through: 180.0, by: tempoStepBPM).map { 60 / $0 }
        var totals = [Double](repeating: 0, count: candidates.count)
        var windows: [ArraySlice<Double>] = []
        var start = onsets[0]
        var first = 0
        while start <= onsets[onsets.count - 1] {
            while first < onsets.count && onsets[first] < start { first += 1 }
            var end = first
            while end < onsets.count && onsets[end] < start + windowSeconds { end += 1 }
            if end - first >= 4 { windows.append(onsets[first..<end]) }
            start += windowStepSeconds
        }
        guard !windows.isEmpty else { return nil }
        for (index, beat) in candidates.enumerated() {
            for window in windows {
                totals[index] += filled(window, beatSeconds: beat).share
            }
        }
        var best = totals.indices.max { totals[$0] < totals[$1] }!
        func nearest(to beat: Double) -> Int? {
            candidates.indices.filter { abs(candidates[$0] - beat) < 0.03 * beat }
                .max { totals[$0] < totals[$1] }
        }
        func bestWindow(_ beat: Double) -> (share: Double, anchor: Double)? {
            let enough = windows.filter { $0.count >= anchorPeaks }
            return (enough.isEmpty ? windows : enough).map { filled($0, beatSeconds: beat) }
                .max { $0.share < $1.share }
        }
        // A grid whose double scores best because notes between its beats fill that double.
        while let slower = nearest(to: candidates[best] * 2),
            totals[slower] >= slowerShare * totals[best],
            let anchor = bestWindow(candidates[slower])?.anchor,
            !addsBeats(onsets, strengths, beatSeconds: candidates[slower], anchor: anchor)
        {
            best = slower
        }
        while let faster = nearest(to: candidates[best] / 2),
            totals[faster] >= fasterShare * totals[best],
            let anchor = bestWindow(candidates[best])?.anchor,
            addsBeats(onsets, strengths, beatSeconds: candidates[best], anchor: anchor)
        {
            best = faster
        }
        if !usualBPM.contains(60 / candidates[best]) {
            for neighbor in [nearest(to: candidates[best] / 2), nearest(to: candidates[best] * 2)] {
                if let neighbor, usualBPM.contains(60 / candidates[neighbor]),
                    totals[neighbor] >= usualShare * totals[best]
                {
                    best = neighbor
                    break
                }
            }
        }
        let beat = candidates[best]
        guard let window = bestWindow(beat) else { return nil }
        return (beat, window.anchor)
    }

    /// Whether the peaks between the beats of a grid `beatSeconds` apart through `anchor` are
    /// as strong as those on them, so that grid's double is the beat and not its half.
    private static func addsBeats(
        _ onsets: [Double], _ strengths: [Float], beatSeconds: Double, anchor: Double
    ) -> Bool {
        var on: [Float] = []
        var between: [Float] = []
        for (onset, strength) in zip(onsets, strengths) {
            var phase = ((onset - anchor) / beatSeconds).truncatingRemainder(dividingBy: 1)
            if phase < 0 { phase += 1 }
            if min(phase, 1 - phase) < matchShare {
                on.append(strength)
            } else if abs(phase - 0.5) < matchShare {
                between.append(strength)
            }
        }
        guard !on.isEmpty, Double(between.count) >= addedShare * Double(on.count) else {
            return false
        }
        let mean = { (values: [Float]) in values.reduce(0, +) / Float(values.count) }
        return mean(between) >= addedStrength * mean(on)
    }

    /// How well a grid at the phase that fills most fits `window`'s peaks: the geometric mean
    /// of the share of its beats that have a peak and the share of the peaks on it, so neither
    /// a slow grid that random peaks fill nor a fast one with empty beats scores well; and a
    /// peak at that phase.
    private static func filled(_ window: ArraySlice<Double>, beatSeconds: Double)
        -> (share: Double, anchor: Double)
    {
        let bins = 50
        let reach = Int((matchShare * Double(bins) / 2).rounded())
        var histogram = [Int](repeating: 0, count: bins)
        var phases: [Int] = []
        phases.reserveCapacity(window.count)
        for onset in window {
            let phase = onset.truncatingRemainder(dividingBy: beatSeconds) / beatSeconds
            let bin = min(Int(phase * Double(bins)), bins - 1)
            histogram[bin] += 1
            phases.append(bin)
        }
        var bestHits = 0
        var bestBin = 0
        for bin in 0..<bins {
            var hits = 0
            for offset in -reach...reach { hits += histogram[(bin + offset + bins) % bins] }
            if hits > bestHits { (bestHits, bestBin) = (hits, bin) }
        }
        let anchor = zip(window, phases).min {
            circularDistance($0.1, bestBin, bins) < circularDistance($1.1, bestBin, bins)
        }!.0
        let beats = windowSeconds / beatSeconds
        let filled = min(1, Double(bestHits) / beats)
        let onGrid = Double(bestHits) / Double(window.count)
        return ((filled * onGrid).squareRoot(), anchor)
    }

    private static func circularDistance(_ a: Int, _ b: Int, _ bins: Int) -> Int {
        let distance = abs(a - b) % bins
        return min(distance, bins - distance)
    }

    /// The grid fitted to every onset on its beat, found outward from `anchor`, so the tempo's
    /// error is corrected before it adds up to a beat; nil when too few onsets fit.
    private static func fitted(_ onsets: [Double], beatSeconds: Double, anchor: Double)
        -> BeatGrid?
    {
        var line = LineFit(beatSeconds: beatSeconds, anchor: anchor)
        for onset in onsets.sorted(by: { abs($0 - anchor) < abs($1 - anchor) }) {
            let (beat, offset) = line.nearest(onset)
            if abs(offset) < matchShare * line.beatSeconds { line.add(beat: beat, seconds: onset) }
        }
        guard line.matched >= minimumOnBeat else { return nil }
        let beat = line.beatSeconds
        guard beat >= shortestBeat * 0.98, beat <= longestBeat * 1.02 else { return nil }
        var fitting = 0
        var heard = 0
        let first = line.seconds(of: line.lowestBeat)
        let last = line.seconds(of: line.highestBeat)
        for onset in onsets where onset >= first - matchShare * beat {
            guard onset <= last + matchShare * beat else { break }
            heard += 1
            let offset = abs(line.nearest(onset).offset)
            let part = beat / 4
            let partOffset = abs(offset - (offset / part).rounded() * part)
            if offset < matchShare * beat || partOffset < partShare * beat { fitting += 1 }
        }
        let share = Double(fitting) / Double(max(heard, 1))
        let confidence = Float(min(max((share - chanceShare) / (1 - chanceShare), 0), 1))
        guard confidence >= minimumConfidence else { return nil }
        return BeatGrid(
            firstSeconds: first, beatSeconds: beat,
            count: line.highestBeat - line.lowestBeat + 1, confidence: confidence)
    }
}

/// A least-squares line through onsets numbered by their beat, starting from a guess.
private struct LineFit {
    private let guessBeat: Double
    private let anchor: Double
    private var n = 0.0
    private var sumBeat = 0.0
    private var sumSeconds = 0.0
    private var sumBeatSquared = 0.0
    private var sumBeatSeconds = 0.0
    private(set) var lowestBeat = Int.max
    private(set) var highestBeat = Int.min
    var matched: Int { Int(n) }

    init(beatSeconds: Double, anchor: Double) {
        guessBeat = beatSeconds
        self.anchor = anchor
    }

    /// The fitted line, once two beats apart pin it, else the guess.
    private var line: (beat: Double, zero: Double) {
        let spread = n * sumBeatSquared - sumBeat * sumBeat
        guard n >= 4, highestBeat - lowestBeat >= 2, spread > 0 else { return (guessBeat, anchor) }
        let beat = (n * sumBeatSeconds - sumBeat * sumSeconds) / spread
        return (beat, (sumSeconds - beat * sumBeat) / n)
    }

    var beatSeconds: Double { line.beat }

    func seconds(of beat: Int) -> Double { line.zero + Double(beat) * line.beat }

    /// The beat nearest `seconds`, and how far `seconds` is past it.
    func nearest(_ seconds: Double) -> (beat: Int, offset: Double) {
        let (beat, zero) = line
        let index = Int(((seconds - zero) / beat).rounded())
        return (index, seconds - (zero + Double(index) * beat))
    }

    mutating func add(beat: Int, seconds: Double) {
        let k = Double(beat)
        n += 1
        sumBeat += k
        sumSeconds += seconds
        sumBeatSquared += k * k
        sumBeatSeconds += k * seconds
        lowestBeat = min(lowestBeat, beat)
        highestBeat = max(highestBeat, beat)
    }
}
