import Foundation

/// What the trackers heard at one hop of the live analysis (ADR 0261), offline.
package struct TrackerHop: Sendable, Equatable {
    /// The seconds into the track the analysis has heard up to at this hop. Each reading
    /// describes audio a little earlier, the middle of its window: the melody's and the
    /// sweep's half of the struck notes' 4096 points, the drums' a quarter of the live 1024.
    package var seconds: Double
    package var melody: MelodyReading
    package var sweep: SweepReading
    package var drums: DrumReading
    /// The riff and the pattern, which count beats, from `finish`'s beat grid.
    var riff = RiffReading.none
    package var pattern = PatternReading.none
    /// The kick came in as four on the floor while a riff led.
    package var surge = false
}

/// The trackers over a whole file (ADR 0261): the live analyzer hears the track a hop at a
/// time, as `SongMapBuilder`'s does, so each tracker runs the same code it runs live, and
/// each hop's readings are kept; the riff and the drums' pattern, which count beats, run over
/// them once the beat grid is known. A caller that already runs an analyzer over the file
/// hands it each hop's features with `record`; otherwise `add` runs one of its own.
package final class TrackerRun {
    /// A tracker's reading this confident leads; a kick entering up to `leadSeconds` after a
    /// riff led is a surge. The sweep's confidence is capped under it (`SweepReading.trust`),
    /// so of the readings here only the riff's can lead.
    package static let leading: Float = 0.5
    static let leadSeconds = 1.0

    private let rateHz: Double
    /// Where the first sample sits in the track.
    private let startSeconds: Double
    /// Whether the drums read the percussive part of the spectrum (ADR 0463).
    private let splits: Bool
    private lazy var analyzer = LiveAnalyzer(splitsDrums: splits, splitsVoice: false)
    private var hop = [Float](repeating: 0, count: LiveAnalyzer.hopSamples)
    private var hopFill = 0
    private var hops: [TrackerHop] = []
    private var chroma: [SIMD16<Float>] = []

    package init(
        rateHz: Double, startSeconds: Double = 0, splits: Bool = SpectrumSplit.inTheMap
    ) {
        self.rateHz = rateHz
        self.startSeconds = startSeconds
        self.splits = splits
    }

    /// The seconds heard by the end of the `index`th hop, from 0.
    private func seconds(ofHop index: Int) -> Double {
        startSeconds + Double((index + 1) * LiveAnalyzer.hopSamples) / rateHz
    }

    /// How far before a hop's `seconds` the middle of the melody's window is, and where the
    /// drums' flux peaks for a hit, which a split delays by its time median's half.
    var melodyLagSeconds: Double { Double(StruckNotes.points / 2) / rateHz }
    package var drumLagSeconds: Double {
        let hopSeconds = Double(LiveAnalyzer.hopSamples) / rateHz
        let split = splits ? SpectrumSplit.frames(hopSeconds: hopSeconds) / 2 : 0
        return Double(LiveAnalyzer.points / 4) / rateHz + Double(split) * hopSeconds
    }

    /// Keeps the features an analyzer gave after its next hop.
    func record(_ features: LiveFeatures) {
        hops.append(
            TrackerHop(
                seconds: seconds(ofHop: hops.count), melody: features.melody,
                sweep: features.sweep, drums: features.drums))
        chroma.append(features.pitchClasses)
    }

    /// Adds the samples that follow the last ones, mono at the rate given.
    package func add(_ samples: UnsafeBufferPointer<Float>) {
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
                hop.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rateHz) }
                record(analyzer.features)
            }
        }
    }

    /// Each hop's readings, in order, the riff and the pattern counted on `beats`; with no
    /// grid the riff counts in seconds and there is no pattern.
    package func finish(beats: BeatGrid?) -> [TrackerHop] {
        var trackers = BeatTrackers()
        func beat(at seconds: Double) -> BeatTime? {
            guard let beats else { return nil }
            let beat = (seconds - beats.firstSeconds) / beats.beatSeconds
            guard beat >= -0.5, beat <= Double(beats.count) - 0.5 else { return nil }
            return BeatTime(beat: beat, beatSeconds: beats.beatSeconds)
        }
        for index in hops.indices {
            let melodySeconds = hops[index].seconds - melodyLagSeconds
            let drumSeconds = hops[index].seconds - drumLagSeconds
            trackers.advance(
                melody: hops[index].melody, chroma: chroma[index], drums: hops[index].drums,
                melodyBeat: beat(at: melodySeconds), drumBeat: beat(at: drumSeconds),
                melodySeconds: melodySeconds, seconds: hops[index].seconds)
            hops[index].riff = trackers.riff
            hops[index].pattern = trackers.pattern
            hops[index].surge = trackers.surge
        }
        return hops
    }

    /// The trackers over `samples`, mono at `rateHz`, counted on `beats`.
    static func readings(
        of samples: [Float], rateHz: Double, beats: BeatGrid? = nil,
        splits: Bool = SpectrumSplit.inTheMap
    ) -> [TrackerHop] {
        let run = TrackerRun(rateHz: rateHz, splits: splits)
        samples.withUnsafeBufferPointer { run.add($0) }
        return run.finish(beats: beats)
    }
}

/// The trackers that count beats (ADR 0261): the riff and the drums' pattern, and the surge,
/// the kick coming in as four on the floor up to `TrackerRun.leadSeconds` after a riff led.
/// Offline `TrackerRun.finish` steps them a hop at a time on the beat grid; live the director
/// steps them a frame at a time on its beat clock, so both read the same code.
package struct BeatTrackers {
    package private(set) var riff = RiffReading.none
    package private(set) var pattern = PatternReading.none
    private(set) var surge = false
    /// From a surge for as long as the kick stays four on the floor: the lift the lead
    /// voice's surge reports, where `surge` is the one hop the kick came in.
    package private(set) var surging = false
    /// When the riff last led, in `seconds`.
    private var led = -Double.infinity
    /// The two trackers, about 500 bytes, kept out of line and copied on write: the director,
    /// which holds them, is copied whole on the stack, and the tests' threads' stacks are small.
    private var trackers = Trackers()

    private final class Trackers {
        var riff = RiffTracker()
        var pattern = DrumPattern()

        init() {}

        init(_ other: Trackers) {
            riff = other.riff
            pattern = other.pattern
        }
    }

    package init() {}

    /// Hears the melody and the chroma at `melodyBeat` and `melodySeconds`, and the drums at
    /// `drumBeat`, each nil with no beat, all heard by `seconds` into the track.
    package mutating func advance(
        melody: MelodyReading, chroma: SIMD16<Float>, drums: DrumReading, melodyBeat: BeatTime?,
        drumBeat: BeatTime?, melodySeconds: Double, seconds: Double
    ) {
        if !isKnownUniquelyReferenced(&trackers) { trackers = Trackers(trackers) }
        riff = trackers.riff.advance(
            melody: melody, chroma: chroma, beat: melodyBeat, seconds: melodySeconds)
        pattern = trackers.pattern.advance(drums: drums, beat: drumBeat)
        if riff.figureConfidence >= TrackerRun.leading { led = seconds }
        surge = pattern.kickEntered && seconds - led <= TrackerRun.leadSeconds
        surging = surge || surging && pattern.fourOnTheFloor
    }
}
