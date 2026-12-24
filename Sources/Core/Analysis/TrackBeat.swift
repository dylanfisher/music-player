/// The beat of a track wherever its map has one (ADR 0529): the one grid of a steady track, or
/// else the spans, each a grid over part of it. What reads the beat at a place asks this, so
/// a track with spans is read as one with a grid is, and nothing asks which it has.
package struct TrackBeat {
    package let grid: BeatGrid?
    /// Nil where there is a grid, which goes first.
    package let spans: BeatSpans?
    /// The bars on the grid at the track's tempo; nil where there are spans that don't keep
    /// that grid, whose own bars are the ones on the beat.
    package let bars: DeepMap.Bars?

    init(grid: BeatGrid?, spans: BeatSpans?, bars: DeepMap.Bars? = nil) {
        self.grid = grid
        let spans = grid == nil ? spans : nil
        self.spans = spans
        self.bars = bars.flatMap { bars in spans?.keep(bars.grid) ?? true ? bars : nil }
    }

    package var isKnown: Bool { grid != nil || spans != nil }

    /// The grid playing at `seconds`; nil with none, and between spans.
    package func grid(at seconds: Double) -> BeatGrid? {
        grid ?? spans?.index(at: seconds).map { spans!.grid($0) }
    }

    /// The bars playing at `seconds`, sure or not.
    package func bars(at seconds: Double) -> DeepMap.Bars? {
        bars ?? spans.flatMap { spans in spans.index(at: seconds).flatMap(spans.bars) }
    }

    /// Every span's bars, or the whole track's.
    package var everyBars: [DeepMap.Bars] {
        bars.map { [$0] } ?? spans.map { $0.spans.indices.compactMap($0.bars) } ?? []
    }

    /// The track's usual beat in seconds: the grid's, or the spans' median over their beats.
    package var beatSeconds: Double? {
        if let grid { return grid.beatSeconds }
        guard let sorted = spans?.spans.sorted(by: { $0.beatSeconds < $1.beatSeconds })
        else { return nil }
        var left = sorted.reduce(0) { $0 + $1.count } / 2
        return sorted.first {
            left -= $0.count
            return left < 0
        }?.beatSeconds
    }

    package var bpm: Double? { beatSeconds.map { 60 / $0 } }

    /// The bars of the most of the track: the whole track's, or its longest span's.
    package var mainBars: DeepMap.Bars? { everyBars.max { $0.grid.count < $1.grid.count } }

    /// The usual bar's beats: 4 with no bars.
    package var beatsPerBar: Int { mainBars?.beatsPerBar ?? 4 }

    /// The usual bar in seconds, at 120 BPM with no beat.
    package var barSeconds: Double { (beatSeconds ?? 0.5) * Double(beatsPerBar) }

    /// How sure a track `durationSeconds` long is to have a beat all through: the grid's
    /// confidence, or the spans' over the share of the track they cover.
    func confidence(durationSeconds: Double) -> Float {
        if let grid { return grid.confidence }
        guard let spans else { return 0 }
        let covered = spans.spans.reduce(0) { $0 + Double($1.count) * $1.beatSeconds }
        return Float(spans.confidence * min(covered / durationSeconds, 1))
    }

    /// The beat nearest `seconds`, where a beat plays then, half a beat either end of a grid.
    package func nearest(to seconds: Double) -> Double? {
        guard let grid = grid(at: seconds),
            seconds >= grid.firstSeconds - grid.beatSeconds / 2,
            seconds <= grid.seconds(ofBeat: grid.count - 1) + grid.beatSeconds / 2
        else { return nil }
        return grid.seconds(ofBeat: grid.nearestBeat(to: seconds))
    }
}

extension SongMap {
    /// The map's beat. The bars are the deep map's, on the grid at the track's tempo.
    package var beat: TrackBeat {
        TrackBeat(grid: beats, spans: beatSpans, bars: deep?.bars)
    }
}
