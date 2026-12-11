import Foundation
import Testing

@testable import Analysis

/// The trackers' offline run (ADR 0261) on generated audio.
@Suite struct TrackerRunTests {
    /// A file's samples map to one reading a hop, timed by the hop, and the same as an
    /// analyzer run by the caller hands it hop by hop.
    @Test func aFileMapsToOneReadingAHop() {
        let tune: [Double] = [69, 72, 76, 74]
        let samples = TrackerAudio.saw(seconds: 8, gain: 0.2) {
            TrackerAudio.hz(tune[Int($0 / 0.3) % tune.count])
        }
        let hops = TrackerRun.readings(of: samples, rateHz: TrackerAudio.rateHz)
        #expect(hops.count == samples.count / LiveAnalyzer.hopSamples)
        #expect(abs(hops[99].seconds - 100 * 256 / TrackerAudio.rateHz) < 1e-9)
        let lag = TrackerRun(rateHz: TrackerAudio.rateHz).melodyLagSeconds
        let confident = hops.filter { $0.seconds > 3 && $0.melody.confidence >= 0.5 }
        let right = confident.filter {
            abs(Double($0.melody.key) - tune[Int(($0.seconds - lag) / 0.3) % tune.count]) < 0.5
        }
        #expect(confident.count > hops.count / 4, "\(confident.count) of \(hops.count)")
        #expect(Double(right.count) >= 0.85 * Double(confident.count), "\(right.count)")

        let run = TrackerRun(rateHz: TrackerAudio.rateHz)
        TrackerAudio.analyze(samples, hop: LiveAnalyzer.hopSamples) { _, features in
            run.record(features)
        }
        #expect(run.finish() == hops)
    }
}
