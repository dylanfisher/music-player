import Foundation

/// The harmony over a track from its frames' pitch classes (ADR 0274): the key in windows,
/// joined by a path that pays for each change, so a key holds until the music leaves it; how
/// often the chord changes; and the roughness of the notes sounding together.
enum Harmony {
    /// Krumhansl and Kessler's profiles of how well each pitch class fits a major and a minor
    /// key, from the tonic up.
    static let majorProfile: [Float] = [
        6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88,
    ]
    static let minorProfile: [Float] = [
        6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17,
    ]
    /// The windows a key is judged in, and how far apart they start.
    static let windowSeconds = 30.0
    static let stepSeconds = 10.0
    /// What a change of key costs the path, in correlation.
    static let changeCost: Float = 0.2
    /// The correlation from which a window's key is sure, and under which it says nothing.
    static let sureCorrelation: ClosedRange<Float> = 0.45...0.8
    /// Under this mean confidence the track has no clear key, and no spans.
    static let leastKeyConfidence: Float = 0.2
    /// A chord change: the beat's pitch classes this far, as one less their cosine, from the
    /// beat's before.
    static let chordChange: Float = 0.15
    /// The roughness of each interval class, from a unison to a tritone: the minor second
    /// roughest, the major second and the tritone less, the rest consonant.
    static let intervalRoughness: [Float] = [0, 1, 0.5, 0, 0, 0, 0.6]

    /// The keys of a track whose frames hold `chroma`, 12 values each, `frameSeconds` apart.
    static func keys(chroma: [Float], frameSeconds: Double, durationSeconds: Double)
        -> [DeepMap.KeySpan]
    {
        let frames = chroma.count / 12
        let windowFrames = Int(windowSeconds / frameSeconds)
        let stepFrames = Int(stepSeconds / frameSeconds)
        var correlations: [[Float]] = []
        var starts: [Double] = []
        var start = 0
        while start < frames {
            let end = min(frames, start + windowFrames)
            guard end - start >= windowFrames / 3 else { break }
            var mean = [Float](repeating: 0, count: 12)
            for frame in start..<end {
                for pitch in 0..<12 { mean[pitch] += chroma[frame * 12 + pitch] }
            }
            correlations.append(keyCorrelations(mean))
            starts.append(Double(start) * frameSeconds)
            start += stepFrames
        }
        guard !correlations.isEmpty else { return [] }
        let path = cheapestPath(correlations)
        var spans: [DeepMap.KeySpan] = []
        var confidences: [Float] = []
        for (window, key) in path.enumerated() {
            let sure = sureness(correlations[window][key])
            let windowStart = starts[window]
            if let last = spans.last, last.tonic == key % 12, last.minor == (key >= 12) {
                confidences.append(sure)
                spans[spans.count - 1].confidence = DeepMath.mean(confidences)
            } else {
                // A change is placed in the middle of the overlap of the windows on its sides.
                let seconds = window == 0 ? 0 : windowStart + (windowSeconds - stepSeconds) / 2
                if !spans.isEmpty { spans[spans.count - 1].endSeconds = seconds }
                confidences = [sure]
                spans.append(
                    DeepMap.KeySpan(
                        startSeconds: seconds, endSeconds: durationSeconds, tonic: key % 12,
                        minor: key >= 12, confidence: sure))
            }
        }
        let overall = DeepMath.mean(path.indices.map { sureness(correlations[$0][path[$0]]) })
        return overall < leastKeyConfidence ? [] : spans.filter { $0.endSeconds > $0.startSeconds }
    }

    /// The key changes: each span's start after the first.
    static func keyChanges(_ keys: [DeepMap.KeySpan]) -> [DeepMap.Moment] {
        keys.dropFirst().map {
            DeepMap.Moment(kind: .keyChange, seconds: $0.startSeconds, confidence: $0.confidence)
        }
    }

    /// The Pearson correlation of `chroma` with each of the 24 keys' profiles, the 12 major
    /// keys first.
    static func keyCorrelations(_ chroma: [Float]) -> [Float] {
        (0..<24).map { key in
            let profile = key < 12 ? majorProfile : minorProfile
            let tonic = key % 12
            let rotated = (0..<12).map { profile[($0 - tonic + 12) % 12] }
            return correlation(chroma, rotated)
        }
    }

    private static func correlation(_ a: [Float], _ b: [Float]) -> Float {
        let meanA = DeepMath.mean(a)
        let meanB = DeepMath.mean(b)
        var sab: Float = 0
        var saa: Float = 0
        var sbb: Float = 0
        for index in a.indices {
            sab += (a[index] - meanA) * (b[index] - meanB)
            saa += (a[index] - meanA) * (a[index] - meanA)
            sbb += (b[index] - meanB) * (b[index] - meanB)
        }
        return saa > 1e-12 ? sab / (saa * sbb).squareRoot() : 0
    }

    private static func sureness(_ correlation: Float) -> Float {
        DeepMath.clamp(
            (correlation - sureCorrelation.lowerBound)
                / (sureCorrelation.upperBound - sureCorrelation.lowerBound))
    }

    /// The keys, one a window, that sum the most correlation less `changeCost` a change.
    private static func cheapestPath(_ correlations: [[Float]]) -> [Int] {
        var totals = correlations[0]
        var from: [[Int]] = []
        for window in correlations.dropFirst() {
            let best = totals.indices.max { totals[$0] < totals[$1] }!
            var next = [Float](repeating: 0, count: 24)
            var choice = [Int](repeating: 0, count: 24)
            for key in 0..<24 {
                let stay = totals[key]
                let move = totals[best] - changeCost
                (next[key], choice[key]) = stay >= move ? (stay, key) : (move, best)
                next[key] += window[key]
            }
            totals = next
            from.append(choice)
        }
        var key = totals.indices.max { totals[$0] < totals[$1] }!
        var path = [key]
        for choice in from.reversed() {
            key = choice[key]
            path.append(key)
        }
        return path.reversed()
    }

    /// How many times a bar the chord changes, from each beat's pitch classes as a unit
    /// vector, and how sure: as sure as the pitch classes are peaked, since a beat of drums
    /// alone spreads them evenly.
    static func chordRate(beatChroma: [[Float]], beatsPerBar: Int) -> (
        perBar: Float, confidence: Float
    ) {
        guard beatChroma.count > beatsPerBar * 4 else { return (0, 0) }
        var changes = 0
        var peaks: [Float] = []
        for beat in 1..<beatChroma.count {
            if 1 - DeepMath.dot(beatChroma[beat], beatChroma[beat - 1]) > chordChange {
                changes += 1
            }
            let chroma = beatChroma[beat]
            let mean = DeepMath.mean(chroma)
            if mean > 1e-6 { peaks.append((chroma.max() ?? 0) / mean) }
        }
        let perBar = Float(changes) / Float(beatChroma.count - 1) * Float(beatsPerBar)
        // A unit vector of 12 equal values peaks at 1 over its mean; one note alone at 12.
        let peaked = DeepMath.clamp((DeepMath.mean(peaks) - 1.6) / 1.5)
        return (perBar, peaked)
    }

    /// The roughness of `chroma`'s pitch classes sounding together, 0 for a triad to near 1
    /// for a cluster of semitones: the share of each pair's weight its interval's roughness
    /// is. Each class is read over the classes' mean, since a note's peak leaks into the
    /// classes beside it.
    static func roughness(_ chroma: ArraySlice<Float>) -> Float {
        let mean = DeepMath.mean(chroma)
        let values = chroma.map { max(0, $0 - mean) }
        var rough: Float = 0
        var all: Float = 0
        for a in 0..<12 {
            for b in (a + 1)..<12 {
                let weight = values[a] * values[b]
                let interval = min(b - a, 12 - (b - a))
                rough += weight * intervalRoughness[interval]
                all += weight
            }
        }
        return all > 1e-9 ? rough / all : 0
    }

    /// The roughness a second at a time.
    static func dissonance(chroma: [Float], frameSeconds: Double) -> [Float] {
        let frames = chroma.count / 12
        let perSecond = max(1, Int((1 / frameSeconds).rounded()))
        return stride(from: 0, to: frames, by: perSecond).map { first in
            var mean = [Float](repeating: 0, count: 12)
            let end = min(frames, first + perSecond)
            for frame in first..<end {
                for pitch in 0..<12 { mean[pitch] += chroma[frame * 12 + pitch] }
            }
            return roughness(mean[...])
        }
    }
}
