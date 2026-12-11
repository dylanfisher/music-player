import Foundation

/// What the trackers heard at one hop of the live analysis (ADR 0261), offline.
struct TrackerHop: Sendable, Equatable {
    /// The seconds into the track the analysis has heard up to at this hop. Each reading
    /// describes audio a little earlier, the middle of its window: the melody's half of the
    /// struck notes' 4096 points.
    var seconds: Double
    var melody: MelodyReading
}

/// The trackers over a whole file (ADR 0261): the live analyzer hears the track a hop at a
/// time, as `SongMapBuilder`'s does, so each tracker runs the same code it runs live, and
/// each hop's readings are kept. A caller that already runs an analyzer over the file hands
/// it each hop's features with `record`; otherwise `add` runs one of its own.
final class TrackerRun {
    private let rateHz: Double
    /// Where the first sample sits in the track.
    private let startSeconds: Double
    private lazy var analyzer = LiveAnalyzer()
    private var hop = [Float](repeating: 0, count: LiveAnalyzer.hopSamples)
    private var hopFill = 0
    private var hops: [TrackerHop] = []

    init(rateHz: Double, startSeconds: Double = 0) {
        self.rateHz = rateHz
        self.startSeconds = startSeconds
    }

    /// The seconds heard by the end of the `index`th hop, from 0.
    private func seconds(ofHop index: Int) -> Double {
        startSeconds + Double((index + 1) * LiveAnalyzer.hopSamples) / rateHz
    }

    /// How far before a hop's `seconds` the middle of the melody's window is.
    var melodyLagSeconds: Double { Double(StruckNotes.points / 2) / rateHz }

    /// Keeps the features an analyzer gave after its next hop.
    func record(_ features: LiveFeatures) {
        hops.append(TrackerHop(seconds: seconds(ofHop: hops.count), melody: features.melody))
    }

    /// Adds the samples that follow the last ones, mono at the rate given.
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
                hop.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: rateHz) }
                record(analyzer.features)
            }
        }
    }

    /// Each hop's readings, in order.
    func finish() -> [TrackerHop] {
        hops
    }

    /// The trackers over `samples`, mono at `rateHz`.
    static func readings(of samples: [Float], rateHz: Double) -> [TrackerHop] {
        let run = TrackerRun(rateHz: rateHz)
        samples.withUnsafeBufferPointer { run.add($0) }
        return run.finish()
    }
}
