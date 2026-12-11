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
    static let leading: Float = 0.5
    static let leadSeconds = 1.0

    private let rateHz: Double
    /// Where the first sample sits in the track.
    private let startSeconds: Double
    private lazy var analyzer = LiveAnalyzer()
    private var hop = [Float](repeating: 0, count: LiveAnalyzer.hopSamples)
    private var hopFill = 0
    private var hops: [TrackerHop] = []
    private var chroma: [SIMD16<Float>] = []

    package init(rateHz: Double, startSeconds: Double = 0) {
        self.rateHz = rateHz
        self.startSeconds = startSeconds
    }

    /// The seconds heard by the end of the `index`th hop, from 0.
    private func seconds(ofHop index: Int) -> Double {
        startSeconds + Double((index + 1) * LiveAnalyzer.hopSamples) / rateHz
    }

    /// How far before a hop's `seconds` the middle of the melody's window is, and where the
    /// drums' flux peaks for a hit.
    var melodyLagSeconds: Double { Double(StruckNotes.points / 2) / rateHz }
    var drumLagSeconds: Double { Double(LiveAnalyzer.points / 4) / rateHz }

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
        var riff = RiffTracker()
        var pattern = DrumPattern()
        var led = -Double.infinity
        func beat(at seconds: Double) -> BeatTime? {
            guard let beats else { return nil }
            let beat = (seconds - beats.firstSeconds) / beats.beatSeconds
            guard beat >= -0.5, beat <= Double(beats.count) - 0.5 else { return nil }
            return BeatTime(beat: beat, beatSeconds: beats.beatSeconds)
        }
        for index in hops.indices {
            let melodySeconds = hops[index].seconds - melodyLagSeconds
            let drumSeconds = hops[index].seconds - drumLagSeconds
            hops[index].riff = riff.advance(
                melody: hops[index].melody, chroma: chroma[index], beat: beat(at: melodySeconds),
                seconds: melodySeconds)
            hops[index].pattern = pattern.advance(
                drums: hops[index].drums, beat: beat(at: drumSeconds))
            if hops[index].riff.figureConfidence >= Self.leading { led = hops[index].seconds }
            hops[index].surge =
                hops[index].pattern.kickEntered && hops[index].seconds - led <= Self.leadSeconds
        }
        return hops
    }

    /// The trackers over `samples`, mono at `rateHz`, counted on `beats`.
    static func readings(
        of samples: [Float], rateHz: Double, beats: BeatGrid? = nil
    ) -> [TrackerHop] {
        let run = TrackerRun(rateHz: rateHz)
        samples.withUnsafeBufferPointer { run.add($0) }
        return run.finish(beats: beats)
    }
}
