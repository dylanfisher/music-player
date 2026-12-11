import Foundation
import Testing

@testable import Analysis

extension TrackerTests {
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
            #expect(run.finish(beats: nil) == hops)
        }

        /// A riff, then the kick coming in on every beat at beat 40: on the beat grid the riff is
        /// a one-beat figure, and the kick's entrance is one surge, on its sixth beat.
        @Test func aKickEnteringUnderARiffIsASurge() {
            let seconds = 36.0
            let steps: [Double] = [0, 3, 7, 12]
            let riff = TrackerAudio.saw(seconds: seconds, gain: 0.15) {
                TrackerAudio.hz(57 + steps[Int($0 / 0.125) % steps.count])
            }
            var drums = SongAudio(seconds: seconds)
            for beat in 40..<72 { drums.kick(at: Double(beat) * 0.5, gain: 0.6) }
            let grid = BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 72, confidence: 1)
            let hops = TrackerRun.readings(
                of: TrackerAudio.mix(riff, drums.samples), rateHz: TrackerAudio.rateHz, beats: grid)
            #expect(
                hops[hops.count - 200].riff.figureBeats == 1
                    && hops[hops.count - 200].riff.figureConfidence >= 0.5,
                "\(hops[hops.count - 200].riff)")
            let surges = hops.filter(\.surge)
            #expect(surges.count == 1, "\(surges.map(\.seconds))")
            #expect(
                surges.first.map { $0.seconds > 22.5 && $0.seconds < 23.6 } == true,
                "\(surges.map(\.seconds))")
            let early = hops.filter { $0.seconds < 20 && $0.pattern.fourOnTheFloor }
            #expect(early.isEmpty, "\(early.first.map(\.seconds) as Any)")
        }
    }
}
