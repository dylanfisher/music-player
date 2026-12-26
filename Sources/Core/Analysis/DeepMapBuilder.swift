import Foundation

/// Makes the deep map (ADR 0274) from what the pass over a file collected, after the map's
/// frames, beats and sections are made: the bars, the tempo over time, what repeats (which
/// places the deep map's sections), the harmony, the pulsing, the texture, the moments and
/// the shape.
enum DeepMapBuilder {
    /// The seconds of a track's edge that a join reads, and how far into the track its head
    /// starts: the analysis's bands take a few hits to settle.
    static let edgeSeconds = 1.0
    static let settleSeconds = 0.3
    /// Bars whose length is at least this sure place the sections from what repeats. The
    /// downbeat doesn't matter: bars that all start on beat 3 repeat as those on beat 1 do.
    static let meterForStructure: Float = 0.5

    /// The deep map of a track whose map has `sections`, on `grid`, the grid at the track's
    /// tempo, or where it has none on `spans` with their own bars, and `offGrid` sure its beats
    /// aren't in the music (`BeatGrid.Found`). `sectionsFrom` makes sections with more boundaries,
    /// and confirmed ones, as `SectionFinder.sections` takes them.
    static func build(
        _ input: DeepMapInput, grid: BeatGrid?, spans: BeatSpans? = nil, doubledByMids: Float,
        offGrid: Float,
        sections: [SongSection],
        frames: MomentFinder.Frames, durationSeconds: Double,
        sectionsFrom: ([Double], [Double]) -> [SongSection]
    ) -> DeepMap {
        let frameSeconds = frames.frameSeconds
        let accents = grid.map { BarFinder.accents($0, input, frameSeconds: frameSeconds) }
        var bars = grid.flatMap { grid in
            accents.flatMap {
                BarFinder.bars(grid, $0, doubledByMids: doubledByMids, offGrid: offGrid)
            }
        }
        let tempoSpans = BarFinder.tempoSpans(
            input, reference: grid?.bpm, durationSeconds: durationSeconds)
        let tempoChanges = BarFinder.tempoChanges(tempoSpans)
        let units = StructureFinder.units(
            starts: StructureFinder.unitStarts(
                grid: grid, bars: bars, durationSeconds: durationSeconds),
            end: durationSeconds, input: input, frameSeconds: frameSeconds)
        if let grid, let found = bars,
            let firstBar = units.starts.firstIndex(where: {
                abs($0 - grid.seconds(ofBeat: found.firstDownbeat)) < 1e-6
            })
        {
            // The phrase from the bars' novelty against the four bars on each side.
            let novelty = StructureFinder.novelty(units, kernel: StructureFinder.shortKernel)
            let barCount = (grid.count - found.firstDownbeat) / found.beatsPerBar
            bars = BarFinder.phrased(
                found, change: Array(novelty[firstBar..<min(novelty.count, firstBar + barCount)]))
        }
        let beat = TrackBeat(grid: grid, spans: spans, bars: bars)
        var placed = sections
        if let bars, bars.meterConfidence >= meterForStructure {
            let found = StructureFinder.boundaries(
                units, minimumGap: SectionFinder.shortestSeconds)
            let changes = tempoChanges.map(\.seconds)
            placed = sectionsFrom(found.all + changes, found.confirmed + changes)
        } else if !tempoChanges.isEmpty {
            let changes = tempoChanges.map(\.seconds)
            placed = sectionsFrom(changes, changes)
        }
        let lettered = StructureFinder.letters(units, sections: placed)
        let peaks = RhythmReader.Peaks(input)
        let fakes = MomentFinder.fakeDrops(frames, sections: placed)
        let readings = placed.indices.map { index -> DeepMap.SectionReading in
            let (start, end) = (placed[index].startSeconds, placed[index].endSeconds)
            let middle = (start + end) / 2
            let rhythm = RhythmReader.rhythm(
                from: start, to: end, peaks: peaks, grid: beat.grid(at: middle),
                bars: beat.bars(at: middle))
            return DeepMap.SectionReading(
                letter: lettered.letters[index].letter, prime: lettered.letters[index].prime,
                letterConfidence: lettered.letters[index].confidence, rhythm: rhythm.rhythm,
                swing: rhythm.swing, rhythmConfidence: rhythm.confidence,
                fakeDrop: fakes.sectionFakes[index])
        }
        let keys = Harmony.keys(
            chroma: input.chroma, frameSeconds: frameSeconds, durationSeconds: durationSeconds)
        let chords =
            accents.map {
                Harmony.chordRate(beatChroma: $0.chroma, beatsPerBar: bars?.beatsPerBar ?? 4)
            } ?? (0, 0)
        let reverb = TextureReader.reverb(input, durationSeconds: durationSeconds)
        let grain = TextureReader.grain(input, grid: grid)
        let hits = zip(peaks.low.times + peaks.mid.times, peaks.low.strengths + peaks.mid.strengths)
            .sorted { $0.0 < $1.0 }
        // A riser builds to a drop, a beat's: without a beat a climb in brightness is a
        // crescendo, as a string quartet's is.
        var moments = MomentFinder.tension(frames).filter { beat.isKnown || $0.kind != .riser }
        let closeHits = BeatGrid.peaks(
            input.midFlux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds,
            reachSeconds: MomentFinder.rollReachSeconds)
        moments += MomentFinder.rolls(
            midPeaks: closeHits.times, grid: grid, bars: bars, durationSeconds: durationSeconds)
        // A drop is a beat's: without one a swell that falls back is no fake drop.
        if beat.isKnown { moments += fakes.moments }
        moments += MomentFinder.levelMoments(frames, peaks: hits.map { ($0.0, $0.1) })
        // A rest before a drop the stops' reading missed.
        moments += fakes.rests.filter { rest in
            !moments.contains {
                $0.kind == .stop && $0.seconds < rest.endSeconds! && rest.seconds < $0.endSeconds!
            }
        }
        if let largest = MomentFinder.largestHit(peaks: hits.map { ($0.0, $0.1) }) {
            moments.append(largest)
        }
        for bars in beat.everyBars {
            moments += MomentFinder.fills(
                hits: (peaks.mid.times + peaks.high.times).sorted(), grid: bars.grid, bars: bars)
        }
        moments += Harmony.keyChanges(keys)
        moments += tempoChanges
        moments = moments.filter { $0.seconds <= durationSeconds }.map {
            var moment = $0
            if let end = moment.endSeconds, end > durationSeconds {
                moment.endSeconds = durationSeconds > moment.seconds ? durationSeconds : nil
            }
            return moment
        }.sorted { $0.seconds < $1.seconds }
        let drops = DropReader.read(
            frames, sections: sections, deep: moments, beat: beat)
        // Read after the drops, which it defers to, each placed after the moments at its time.
        let returns = BassReturns.find(
            frames, beat: beat,
            drops: drops.map(\.seconds)
                + sections.filter { $0.kind == .drop }.map(\.startSeconds))
        for moment in returns where moment.seconds <= durationSeconds {
            moments.insert(
                moment,
                at: moments.firstIndex { $0.seconds > moment.seconds } ?? moments.endIndex)
        }
        let shape = MomentFinder.shape(
            frames, sections: placed, letters: readings.map(\.letter), hasGrid: beat.isKnown)
        let chroma =
            bars == nil
            ? Data()
            : accents.map { accents in
                DeepMath.codes(
                    accents.chroma.flatMap { beat in
                        let top = max(beat.max() ?? 0, 1e-6)
                        return beat.map { $0 / top }
                    })
            } ?? Data()
        var deep = DeepMap(
            bars: bars, tempoSpans: tempoSpans, keys: keys, chordChangesPerBar: chords.perBar,
            chordConfidence: chords.confidence, chroma: chroma,
            dissonance: DeepMath.codes(
                Harmony.dissonance(chroma: input.chroma, frameSeconds: frameSeconds)),
            sections: placed, readings: readings, refrain: lettered.refrain,
            refrainConfidence: lettered.refrainConfidence,
            pulses: PulseReader.pulses(input, grid: grid, durationSeconds: durationSeconds)
                .filter { $0.confidence >= PulseReader.leastConfidence },
            reverbSeconds: reverb.seconds, reverbConfidence: reverb.confidence,
            grain: grain.grain, grainConfidence: grain.confidence, moments: moments,
            loudnessRangeDB: max(0, shape.rangeDB), arc: shape.arc,
            arcConfidence: shape.confidence, peakSeconds: shape.peakSeconds,
            units: units.starts, surprise: DeepMath.codes(StructureFinder.surprise(units)),
            head: edge(frames, input, at: settleSeconds),
            tail: edge(frames, input, at: durationSeconds - edgeSeconds),
            drops: drops)
        deep.reverb = reverb.course
        deep.loops = LoopFinder.loops(
            beat, input, frameSeconds: frameSeconds, durationSeconds: durationSeconds)
        return deep
    }

    /// The second of the track from `seconds`.
    private static func edge(
        _ frames: MomentFinder.Frames, _ input: DeepMapInput, at seconds: Double
    )
        -> DeepMap.Edge
    {
        let first = min(max(0, frames.frames(seconds)), frames.count - 1)
        let end = min(frames.count, max(first + 1, frames.frames(seconds + edgeSeconds)))
        var bands = [Float](repeating: 0, count: LiveAnalyzer.bandCount)
        var level: Float = 0
        for frame in first..<end {
            level += frames.level[frame]
            for band in bands.indices { bands[band] += frames.band(frame, band) }
        }
        let count = Float(end - first)
        let silent = (first..<end).filter { frames.level[$0] < IntensityMix.silentLevel }.count
        return DeepMap.Edge(
            level: DeepMath.clamp(level / count), bands: bands.map { DeepMath.clamp($0 / count) },
            silent: silent * 2 >= end - first)
    }
}
