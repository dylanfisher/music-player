import Foundation
import QuartzCore
import Testing

@testable import Analysis
@testable import Playback

/// Feeds a 120 Hz frame's worth of audio at a time.
private final class SteadyAudio: PlayedAudio, @unchecked Sendable {
    var phase = 0.0
    var clock = 0
    var seed: UInt64 = 1
    func tap(_ on: Bool) {}
    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples? {
        let count = 400
        for index in 0..<count {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let noise = Float(Int64(bitPattern: seed >> 11) % 2_000) / 2_000 - 0.5
            phase += 2 * .pi * 110 / 48_000
            clock += 1
            // A kick every half second, a hat on each eighth, and two held chords.
            let beat = clock % 24_000
            let eighth = clock % 6_000
            let sweep = sin(phase * 0.5 * Double(beat) / 400 + phase)
            let kick = beat < 6_000 ? Float(exp(-Double(beat) / 1_500) * sweep) : 0
            let hat = eighth < 1_200 ? noise * Float(exp(-Double(eighth) / 300)) : 0
            let chord = Float(sin(phase * 4.0) + sin(phase * 5.04) + sin(phase * 6.0)) * 0.08
            samples[index] =
                0.3 * Float(sin(phase)) + 0.2 * noise * 0.3 + 0.6 * kick + 0.5 * hat + chord
        }
        return PlayedSamples(count: count, sampleRateHz: 48_000)
    }
}

/// What the live analysis costs the render thread a frame, as the app calls it at 120 Hz.
/// Runs only with `ANALYSIS_PERF` set.
@Test(.enabled(if: ProcessInfo.processInfo.environment["ANALYSIS_PERF"] != nil))
func measureTheLiveAnalysisCostAFrame() {
    let analysis = LiveAnalysis(SteadyAudio())
    analysis.isTapping = true
    var times: [Double] = []
    for frame in 0..<1_200 {
        let start = CACurrentMediaTime()
        _ = analysis.features(now: Double(frame) / 120)
        if frame >= 120 { times.append((CACurrentMediaTime() - start) * 1_000) }
    }
    times.sort()
    let mean = times.reduce(0, +) / Double(times.count)
    print(
        String(
            format: "live analysis ms a frame: mean %.2f p95 %.2f worst %.2f", mean,
            times[times.count * 95 / 100], times.last ?? 0))
}
