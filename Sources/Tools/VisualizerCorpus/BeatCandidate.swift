import Analysis
import Foundation

/// Music Understanding's beats as a candidate grid for a track (99v0c2, ADR 0279): its steady
/// spans, how far the deep map's tempo agrees with them, and the confidence the framework
/// doesn't give, derived from those and the track's calm. On a track with a deep grid it also
/// says how many of the spans' beats land on that grid's beats and how many half a beat off,
/// which a gate made of steadiness and tempo can't see.
struct BeatCandidate: Equatable {
    typealias Span = BeatSpans.Span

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
    /// Of the spans of a candidate that passes, how many the phase check against the map's
    /// low peaks keeps, which is what the map stores (`BeatSpans.make`, ADR 0301); nil where
    /// it doesn't pass or the map has no low peaks.
    var kept: Int?

    var passes: Bool { confidence >= BeatSpans.leastConfidence }

    /// The candidate of `reading`'s beats on `map`.
    static func make(reading: MusicReading, map: SongMap?) -> BeatCandidate {
        let spans = BeatSpans.spans(reading.beats)
        let inSpans = spans.reduce(0) { $0 + $1.count }
        let steadiness = reading.beats.isEmpty ? 0 : Double(inSpans) / Double(reading.beats.count)
        let agreement = BeatSpans.agreement(spans, map?.deep?.tempoSpans ?? [])
        let calm = map?.character.calm ?? 1
        let reference = map?.deep?.bars?.grid ?? map?.beats
        var candidate = BeatCandidate(
            spans: spans, beats: reading.beats.count, steadiness: steadiness,
            agreement: agreement, calm: calm,
            confidence: calm >= BeatSpans.mostCalm ? 0 : steadiness * (agreement ?? 0),
            hasGrid: reference != nil)
        if let reference {
            (candidate.onBeat, candidate.halfBeatOff) = phase(spans, against: reference)
        }
        if candidate.passes, let map, !map.lowPeaks.isEmpty {
            let stored = BeatSpans.make(
                beats: reading.beats, calm: calm, tempoSpans: map.deep?.tempoSpans ?? [],
                lowPeaks: map.lowPeaks)
            candidate.kept = stored?.spans.count ?? 0
        }
        return candidate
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
