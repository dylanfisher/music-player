import Analysis
import Foundation

/// Music Understanding's beats as a candidate grid for a track (99v0c2, ADR 0279): its steady
/// spans, how far the deep map's tempo agrees with them, and the confidence the framework
/// doesn't give, derived from those and the track's calm. On a track with a deep grid it also
/// says how many of the spans' beats land on that grid's beats and how many half a beat off,
/// which a gate made of steadiness and tempo can't see.
struct BeatCandidate: Equatable {
    /// A stretch of the framework's beats that one line through them fits.
    struct Span: Equatable {
        var firstSeconds: Double
        var beatSeconds: Double
        var count: Int

        var bpm: Double { 60 / beatSeconds }
        var lastSeconds: Double { firstSeconds + Double(count - 1) * beatSeconds }
        var beats: [Double] { (0..<count).map { firstSeconds + Double($0) * beatSeconds } }
    }

    /// The farthest, in seconds, a beat may sit from the line through its span.
    static let spanFitSeconds = 0.05
    /// The fewest beats a span keeps.
    static let leastSpanBeats = 32
    /// A span's tempo agrees with a deep tempo span's within this share, at half, one or
    /// double.
    static let tempoAgreement = 0.05
    /// At or over this calm a track has no candidate: the deep map reads calm music as having
    /// no pulse on purpose.
    static let mostCalm: Float = 0.4
    /// The least confidence that passes the gate.
    static let leastConfidence = 0.5

    var spans: [Span]
    /// The framework's beats.
    var beats: Int
    /// The share of the beats inside a span.
    var steadiness: Double
    /// Of the spans' seconds inside one of the deep map's tempo spans, the share inside one
    /// whose tempo agrees; nil where no tempo span meets a span.
    var agreement: Double?
    var calm: Float
    /// Steadiness times agreement, none without agreement or at `mostCalm` or over.
    var confidence: Double
    /// Whether the deep map has a grid, the bars' or else the felt one, to check the spans
    /// against; of the spans' beats inside it, the share within the beat tolerance of its
    /// beats, and of the points halfway between them.
    var hasGrid: Bool
    var onBeat: Double?
    var halfBeatOff: Double?

    var passes: Bool { confidence >= Self.leastConfidence }

    /// The candidate of `reading`'s beats on `map`.
    static func make(reading: MusicReading, map: SongMap?) -> BeatCandidate {
        let spans = spans(reading.beats)
        let inSpans = spans.reduce(0) { $0 + $1.count }
        let steadiness = reading.beats.isEmpty ? 0 : Double(inSpans) / Double(reading.beats.count)
        let agreement = agreement(spans, map?.deep?.tempoSpans ?? [])
        let calm = map?.character.calm ?? 1
        let reference = map?.deep?.bars?.grid ?? map?.beats
        var candidate = BeatCandidate(
            spans: spans, beats: reading.beats.count, steadiness: steadiness,
            agreement: agreement, calm: calm,
            confidence: calm >= mostCalm ? 0 : steadiness * (agreement ?? 0),
            hasGrid: reference != nil)
        if let reference {
            (candidate.onBeat, candidate.halfBeatOff) = phase(spans, against: reference)
        }
        return candidate
    }

    /// `beats` cut into spans: from each span's first beat, as many beats as one line fits
    /// within `spanFitSeconds`, the next span starting at the first beat it doesn't; spans
    /// under `leastSpanBeats` or at a tempo `BeatGrid` doesn't store are dropped.
    static func spans(_ beats: [Double]) -> [Span] {
        var spans: [Span] = []
        var start = 0
        while start + 1 < beats.count {
            var fitted = line(beats[start..<(start + 2)])
            var end = start + 2
            while end < beats.count, let next = fits(beats[start...end]) {
                fitted = next
                end += 1
            }
            let span = Span(
                firstSeconds: fitted.first, beatSeconds: fitted.step, count: end - start)
            if span.count >= leastSpanBeats,
                (BeatGrid.shortestBeat * 0.9...BeatGrid.longestBeat * 1.1).contains(
                    span.beatSeconds)
            {
                spans.append(span)
            }
            start = end
        }
        return spans
    }

    /// The least-squares line through `beats` against their index, if every beat is within
    /// `spanFitSeconds` of it.
    private static func fits(_ beats: ArraySlice<Double>) -> (first: Double, step: Double)? {
        let fitted = line(beats)
        let fitsAll = beats.enumerated().allSatisfy { index, seconds in
            abs(seconds - fitted.first - Double(index) * fitted.step) <= spanFitSeconds
        }
        return fitsAll ? fitted : nil
    }

    private static func line(_ beats: ArraySlice<Double>) -> (first: Double, step: Double) {
        let n = Double(beats.count)
        let meanIndex = (n - 1) / 2
        let meanSeconds = beats.reduce(0, +) / n
        var covariance = 0.0
        var variance = 0.0
        for (index, seconds) in beats.enumerated() {
            covariance += (Double(index) - meanIndex) * (seconds - meanSeconds)
            variance += (Double(index) - meanIndex) * (Double(index) - meanIndex)
        }
        let step = covariance / variance
        return (meanSeconds - step * meanIndex, step)
    }

    /// Whether `ours` is `theirs` at half, one or double, within `tempoAgreement`.
    static func agrees(_ ours: Double, _ theirs: Double) -> Bool {
        [0.5, 1, 2].contains { abs(ours * $0 / theirs - 1) <= tempoAgreement }
    }

    /// Of `spans`' seconds inside one of `tempoSpans`, the share inside one whose tempo agrees.
    static func agreement(_ spans: [Span], _ tempoSpans: [DeepMap.TempoSpan]) -> Double? {
        var met = 0.0
        var agreeing = 0.0
        for span in spans {
            for tempo in tempoSpans {
                let overlap =
                    min(span.lastSeconds, tempo.endSeconds)
                    - max(span.firstSeconds, tempo.startSeconds)
                guard overlap > 0 else { continue }
                met += overlap
                if agrees(span.bpm, tempo.bpm) { agreeing += overlap }
            }
        }
        return met > 0 ? agreeing / met : nil
    }

    /// Of `spans`' beats inside `grid`, the share on one of its beats and the share halfway
    /// between two, as `MusicComparison.beatHits` counts a hit at the span's tempo ratio.
    static func phase(_ spans: [Span], against grid: BeatGrid) -> (Double?, Double?) {
        var inside = 0.0
        var on = 0.0
        var off = 0.0
        for span in spans {
            let ratio = span.bpm / grid.bpm
            let step =
                MusicComparison.ratioName(ratio) == "2" ? grid.beatSeconds / 2 : grid.beatSeconds
            var halfway = grid
            halfway.firstSeconds += step / 2
            let count = Double(
                span.beats.filter {
                    $0 >= grid.firstSeconds - MusicComparison.beatTolerance
                        && $0 <= grid.seconds(ofBeat: grid.count - 1)
                            + MusicComparison.beatTolerance
                }.count)
            guard count > 0,
                let (hits, _, _) = MusicComparison.beatHits(span.beats, grid, ratio: ratio),
                let (halfHits, _, _) = MusicComparison.beatHits(span.beats, halfway, ratio: ratio)
            else { continue }
            inside += count
            on += hits * count
            off += halfHits * count
        }
        return inside > 0 ? (on / inside, off / inside) : (nil, nil)
    }
}
