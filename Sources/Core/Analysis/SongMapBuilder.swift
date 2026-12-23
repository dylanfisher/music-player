import Foundation

/// Makes a song's map from its mono samples at the live analysis's rate (ADR 0249): the live
/// analyzer hears the whole track as the tap would deliver it, so the map's bands, level and
/// onsets are the live ones, and each frame of the map averages the analyzer's hops in it.
final class SongMapBuilder {
    /// A frame's profile: the 16 bands and the onset density.
    static let profileDimensions = LiveAnalyzer.bandCount + 1
    /// The flux of a mid or high onset that is a hit, not a texture's flicker: the onsets of
    /// an ambient track are dense but soft, and nearly none this hard, where hard techno has 4
    /// a second. Low onsets don't count: a loud drone's beating fires hard ones.
    static let hitFlux: Float = 0.5
    /// The pulse under which an onset is a new one: as the director counts them, at 120
    /// frames a second, where a pulse must rise by a half.
    static let newOnsetBelow: Float = 0.5
    /// A track at least this calm has no drops: its rises are swells.
    static let calmWithoutDrops: Float = 0.6
    /// The share of the heard frames whose mix is the bottom of the intensity's range.
    static let bottomShare = 0.05

    private let analyzer: LiveAnalyzer
    private let rateHz: Double
    /// Where the first sample sits in the track.
    private let startSeconds: Double
    private var hop = [Float](repeating: 0, count: LiveAnalyzer.hopSamples)
    private var hopFill = 0
    private var hops = 0
    private var levelSums: [Float] = []
    private var lowSums: [Float] = []
    private var bandSums: [Float] = []
    private var hopCounts: [Int] = []
    /// The onsets the live intensity counts: an onset whose group's pulse was under
    /// `newOnsetBelow` the hop before, so a retrigger while it still rings isn't another.
    private var onsetCounts: [Int] = []
    private var hitCounts: [Int] = []
    private var lastPulses = SIMD3<Float>.zero
    /// Each hop's flux and band groups' levels, and each frame's pitch classes, for the deep
    /// map; its low and mid flux are what the beat is found in.
    private var deep: DeepMapInput
    private let chromaReader: ChromaReader
    private var chromaSums: [Float] = []
    private var chromaCounts: [Int] = []
    /// What the readings' courses are made of (ADR 0504).
    private var courses: CourseCollector
    private var notes = NoteCourses()
    private var distortion: DistortionReader
    private var noteReadings = 0

    /// The map reads the trackers for its courses alone (ADR 0504, ADR 0507): without `trackers`
    /// they don't run, as a test that they change nothing else in the map asks. With `splits` the chroma is
    /// read from the harmonic part of the spectrum (ADR 0463).
    init(
        rateHz: Double, startSeconds: Double = 0, trackers: Bool = true,
        splits: Bool = SpectrumSplit.inTheMap
    ) {
        // The map reads no voice, so it never pays for the voice's split (ADR 0481).
        analyzer = LiveAnalyzer(trackers: trackers, live: false, splitsVoice: false)
        self.rateHz = rateHz
        self.startSeconds = startSeconds
        chromaReader = ChromaReader(rateHz: rateHz, splits: splits)
        distortion = DistortionReader(rateHz: rateHz)
        courses = CourseCollector(hopSeconds: Double(LiveAnalyzer.hopSamples) / rateHz)
        // The flux of a click peaks in the hop where the click is a quarter of the window from
        // its end, where the Hann window rises fastest.
        deep = DeepMapInput(
            hopSeconds: Double(LiveAnalyzer.hopSamples) / rateHz,
            firstHopSeconds: startSeconds + Double(LiveAnalyzer.hopSamples) / rateHz
                - Double(LiveAnalyzer.points / 4) / rateHz)
    }

    /// Adds the samples that follow the last ones.
    func add(_ samples: UnsafeBufferPointer<Float>) {
        var offset = 0
        while offset < samples.count {
            let count = min(samples.count - offset, hop.count - hopFill)
            hop.withUnsafeMutableBufferPointer { hop in
                (hop.baseAddress! + hopFill).update(
                    from: samples.baseAddress! + offset, count: count)
            }
            hopFill += count
            offset += count
            if hopFill == hop.count {
                hopFill = 0
                analyzeHop()
            }
        }
    }

    /// One hop at a time, so each of the analyzer's frames is read.
    private func analyzeHop() {
        hop.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rateHz) }
        hops += 1
        let center = windowEnd(hop: hops) - Double(LiveAnalyzer.points / 2) / rateHz
        let frame = max(0, Int(center * SongMap.framesPerSecond))
        while hopCounts.count <= frame {
            levelSums.append(0)
            lowSums.append(0)
            bandSums.append(contentsOf: repeatElement(0, count: LiveAnalyzer.bandCount))
            hopCounts.append(0)
            onsetCounts.append(0)
            hitCounts.append(0)
            chromaSums.append(contentsOf: repeatElement(0, count: 12))
            chromaCounts.append(0)
        }
        let features = analyzer.features
        courses.add(
            features, center: center,
            struck: windowEnd(hop: hops) - Double(LiveAnalyzer.points / 4) / rateHz)
        distortion.add(
            window: analyzer.window, power: analyzer.power,
            isHeard: features.level >= IntensityMix.silentLevel, at: center)
        if analyzer.noteReadings != noteReadings {
            noteReadings = analyzer.noteReadings
            notes.add(
                features.melody, features.sweep,
                at: windowEnd(hop: hops) - Double(StruckNotes.points / 2) / rateHz)
        }
        deep.lowFlux.append(analyzer.flux[0])
        deep.midFlux.append(analyzer.flux[1])
        deep.highFlux.append(analyzer.flux[2])
        let raw = analyzer.raw
        for bands in DeepMap.Pulse.groupBands {
            var sum: Float = 0
            for band in bands { sum += raw[band] }
            deep.groupLevels.append(sum / Float(bands.count))
        }
        if hop.withUnsafeBufferPointer({ chromaReader.add($0) }) {
            // The chroma window's middle, half of it before the hop's end, and a split's delay
            // before that.
            let middle =
                windowEnd(hop: hops)
                - Double(ChromaReader.points / 2 + chromaReader.delaySamples) / rateHz
            let chromaFrame = min(frame, max(0, Int(middle * SongMap.framesPerSecond)))
            for pitch in 0..<12 {
                chromaSums[chromaFrame * 12 + pitch] += chromaReader.chroma[pitch]
            }
            chromaCounts[chromaFrame] += 1
        }
        var low: Float = 0
        for band in LiveAnalyzer.groups[0] { low += features.bands[band] }
        levelSums[frame] += features.level
        lowSums[frame] += low / Float(LiveAnalyzer.groups[0].count)
        for band in 0..<LiveAnalyzer.bandCount {
            bandSums[frame * LiveAnalyzer.bandCount + band] += features.bands[band]
        }
        hopCounts[frame] += 1
        // An onset sets its pulse to exactly 1, which only decays after.
        for group in 0..<3 where features.onsets[group] == 1 {
            if lastPulses[group] < Self.newOnsetBelow { onsetCounts[frame] += 1 }
            if group > 0, analyzer.flux[group] >= Self.hitFlux { hitCounts[frame] += 1 }
        }
        lastPulses = features.onsets
    }

    /// The seconds into the track at which the analysis window of the `hop`th hop (counting
    /// from 1) ends. Every time in a map is the time of the audio it describes: a frame's
    /// values are those of the windows centered in it, and a beat is where the low flux
    /// peaks, a quarter of a window before the end of the window the click is rising in.
    private func windowEnd(hop: Int) -> Double {
        startSeconds + Double(hop * LiveAnalyzer.hopSamples) / rateHz
    }

    /// The beat of the samples added: the felt grid the map keeps and the tempo's grid the
    /// deep map's bars are on.
    func beats() -> BeatGrid.Found {
        BeatGrid.find(
            lowFlux: deep.lowFlux, midFlux: deep.midFlux, highFlux: deep.highFlux,
            firstSeconds: deep.firstHopSeconds,
            hopSeconds: deep.hopSeconds)
    }

    /// The beats of the samples added where no one grid fits their low band, a stretch at a
    /// time; on `grid`, the low and mid bands' together, where the onsets bear it out.
    func stretches(on grid: BeatGrid?, durationSeconds: Double) -> BeatTracker.Reading {
        BeatTracker.stretches(
            lowFlux: deep.lowFlux, midFlux: deep.midFlux, firstSeconds: deep.firstHopSeconds,
            hopSeconds: deep.hopSeconds, durationSeconds: durationSeconds, grid: grid)
    }

    /// The map of the samples added, which last `durationSeconds`: its frames, beats, sections
    /// and character, handed to `first` as soon as they are made, then with its deep map
    /// (ADR 0274), which changes none of them. With `partial`, the map of the samples added
    /// so far, marked partial and without a deep map, and the builder takes more samples after
    /// it (ADR 0427).
    func finish(
        durationSeconds: Double, partial: Bool = false, first: (SongMap) -> Void = { _ in }
    ) -> SongMap {
        let count = SongMap.frameCount(durationSeconds: durationSeconds)
        let bands = LiveAnalyzer.bandCount
        var level = [Float](repeating: 0, count: count)
        var low = [Float](repeating: 0, count: count)
        var bandMeans = [Float](repeating: 0, count: count * bands)
        var onsets = [Float](repeating: 0, count: count)
        var hits = [Float](repeating: 0, count: count)
        var chroma = [Float](repeating: 0, count: count * 12)
        for frame in 0..<count {
            // A frame no hop centered in, as at the very end, holds the one before.
            guard frame < hopCounts.count, hopCounts[frame] > 0 else {
                if frame > 0 {
                    level[frame] = level[frame - 1]
                    low[frame] = low[frame - 1]
                    for band in 0..<bands {
                        bandMeans[frame * bands + band] = bandMeans[(frame - 1) * bands + band]
                    }
                    for pitch in 0..<12 {
                        chroma[frame * 12 + pitch] = chroma[(frame - 1) * 12 + pitch]
                    }
                }
                continue
            }
            let hopsIn = Float(hopCounts[frame])
            level[frame] = levelSums[frame] / hopsIn
            low[frame] = lowSums[frame] / hopsIn
            for band in 0..<bands {
                bandMeans[frame * bands + band] = bandSums[frame * bands + band] / hopsIn
            }
            for pitch in 0..<12 {
                chroma[frame * 12 + pitch] =
                    chromaCounts[frame] > 0
                    ? chromaSums[frame * 12 + pitch] / Float(chromaCounts[frame])
                    : frame > 0 ? chroma[(frame - 1) * 12 + pitch] : 0
            }
            onsets[frame] = Float(onsetCounts[frame])
            hits[frame] = Float(hitCounts[frame])
        }
        let radius = Self.smoothingRadius
        let onsetRate = centeredMean(onsets, radius: radius).map {
            $0 * Float(SongMap.framesPerSecond)
        }
        let hitRate = centeredMean(hits, radius: radius).map { $0 * Float(SongMap.framesPerSecond) }
        let smoothLevel = centeredMean(level, radius: radius)
        let smoothLow = centeredMean(low, radius: radius)
        let mix = Self.mixes(smoothLevel: smoothLevel, smoothLow: smoothLow, onsetRate: onsetRate)
        let (lowest, highest) = Self.mixRange(mix, level: level)
        let intensity = (0..<count).map { frame in
            level[frame] < IntensityMix.silentLevel
                ? 0 : IntensityMix.scaled(mix[frame], lowest: lowest, highest: highest)
        }
        var profiles = [Float](repeating: 0, count: count * Self.profileDimensions)
        for frame in 0..<count {
            let base = frame * Self.profileDimensions
            for band in 0..<bands { profiles[base + band] = bandMeans[frame * bands + band] }
            profiles[base + bands] =
                SectionFinder.onsetWeight * min(onsetRate[frame] / IntensityMix.denseOnsets, 1)
        }
        // The last hops' windows reach past the decoded audio, so a grid can end on a beat
        // after the song, which a map can't hold.
        let found = beats()
        let beats = found.felt?.ending(by: durationSeconds)
        let calm = SongCharacter.calm(level: level, low: low, onsetRate: onsetRate)
        // A grid goes first, and calm music has no pulse on purpose (ADR 0301).
        let reading =
            beats == nil && calm < BeatSpans.mostCalm
            ? self.stretches(on: found.tempo, durationSeconds: durationSeconds)
            : BeatTracker.Reading()
        let stretches = reading.stretches
        let spans = BeatTracker.spans(stretches, bars: stretches.map { _ in nil })
        let beat = TrackBeat(grid: beats, spans: spans)
        let sectionsFrom = { (extra: [Double], confirmed: [Double]) in
            SectionFinder.sections(
                profiles: profiles, dimensions: Self.profileDimensions, intensity: intensity,
                hitRate: hitRate, level: level, frameSeconds: SongMap.frameSeconds,
                durationSeconds: durationSeconds, beat: beat,
                allowsDrops: calm < Self.calmWithoutDrops,
                mergeShorterThan: calm < Self.calmWithoutDrops
                    ? SectionFinder.shortestSeconds : SectionFinder.calmShortestSeconds,
                extra: extra, confirmed: confirmed)
        }
        let sections = sectionsFrom([], [])
        let peakStretches = SectionFinder.peakStretches(
            intensity: intensity, frameSeconds: SongMap.frameSeconds,
            durationSeconds: durationSeconds)
        let frames = (0..<count).map {
            SongMap.Frame(
                intensity: intensity[$0], level: level[$0], low: low[$0], onsetRate: onsetRate[$0])
        }
        let character = SongCharacter(
            level: level, low: low, hitRate: hitRate, onsetRate: onsetRate,
            intensity: intensity, beat: beat, sections: sections, calm: calm)
        let lowPeaks = BeatGrid.peaks(
            deep.lowFlux, firstSeconds: deep.firstHopSeconds, hopSeconds: deep.hopSeconds
        ).times.filter { $0 >= 0 && $0 <= durationSeconds }
        var firstPart = SongMap(
            durationSeconds: durationSeconds, frames: frames, beats: beats,
            sections: sections, peakStretches: peakStretches, character: character,
            lowPeaks: lowPeaks)
        firstPart.beatSpans = spans
        if partial {
            firstPart.partial = true
            return firstPart
        }
        first(firstPart)
        deep.chroma = chroma
        deep.bands = bandMeans
        // The bars are read on the beats the map keeps, the stretches' own where they leave the
        // tempo's grid.
        let tempoGrid =
            stretches.isEmpty || reading.isOnGrid
            ? found.tempo?.ending(by: durationSeconds) : nil
        let barred = BeatTracker.spans(
            stretches,
            bars: tempoGrid == nil
                ? BeatTracker.bars(stretches, deep, frameSeconds: SongMap.frameSeconds)
                : stretches.map { _ in nil })
        var deepMap = DeepMapBuilder.build(
            deep, grid: tempoGrid, spans: barred,
            doubledByMids: found.doubledByMids, offGrid: found.offGrid, sections: sections,
            frames: MomentFinder.Frames(
                level: level, low: low, intensity: intensity, onsetRate: onsetRate,
                bands: bandMeans, frameSeconds: SongMap.frameSeconds),
            durationSeconds: durationSeconds, sectionsFrom: sectionsFrom)
        courses.store(
            in: &deepMap, beat: TrackBeat(grid: found.felt, spans: barred, bars: deepMap.bars),
            durationSeconds: durationSeconds)
        notes.store(in: &deepMap, durationSeconds: durationSeconds)
        deepMap.distortion = distortion.course(durationSeconds: durationSeconds)
        (deepMap.mids, deepMap.highs) = (
            Self.range(of: LiveAnalyzer.groups[1], bandMeans, level: level),
            Self.range(of: LiveAnalyzer.groups[2], bandMeans, level: level)
        )
        var map = SongMap(
            durationSeconds: durationSeconds, frames: frames, beats: beats,
            sections: sections, peakStretches: peakStretches, character: character,
            deep: deepMap, lowPeaks: lowPeaks)
        map.beatSpans = barred
        return map
    }
}

extension SongMapBuilder {
    /// The radius, in frames, of the 3 s the level and low bands are averaged over.
    static var smoothingRadius: Int {
        Int(Double(IntensityMix.smoothingSeconds) * SongMap.framesPerSecond / 2)
    }

    /// The intensity's mix of each frame from its averaged level and low bands and onset rate.
    static func mixes(smoothLevel: [Float], smoothLow: [Float], onsetRate: [Float]) -> [Float] {
        smoothLevel.indices.map {
            IntensityMix.mix(level: smoothLevel[$0], low: smoothLow[$0], onsetRate: onsetRate[$0])
        }
    }

    /// The range of the mean of `bands` over the frames `level` hears, `means` a frame's 16
    /// bands after another; nil where it hears none.
    static func range(of bands: Range<Int>, _ means: [Float], level: [Float]) -> LevelRange? {
        LevelRange(
            of: level.indices.filter { level[$0] >= IntensityMix.silentLevel }.map { frame in
                bands.reduce(0) { $0 + means[frame * LiveAnalyzer.bandCount + $1] }
                    / Float(bands.count)
            })
    }

    /// The bottom and top of the mix over the frames `level` hears. The quietest twentieth of
    /// what's heard reads as the bottom, so a fade in or out isn't the range, which would leave
    /// the whole song at the top of it.
    static func mixRange(_ mix: [Float], level: [Float]) -> (lowest: Float, highest: Float) {
        let sorted = mix.indices.filter { level[$0] >= IntensityMix.silentLevel }.map { mix[$0] }
            .sorted()
        let lowest = sorted.isEmpty ? 0 : sorted[Int(bottomShare * Double(sorted.count - 1))]
        return (lowest, sorted.last ?? 0)
    }
}

/// Each value averaged with those up to `radius` on either side, fewer at the ends.
func centeredMean(_ values: [Float], radius: Int) -> [Float] {
    var sums = [Double](repeating: 0, count: values.count + 1)
    for (index, value) in values.enumerated() { sums[index + 1] = sums[index] + Double(value) }
    return values.indices.map { index in
        let low = max(0, index - radius)
        let high = min(values.count, index + radius + 1)
        return Float((sums[high] - sums[low]) / Double(high - low))
    }
}
