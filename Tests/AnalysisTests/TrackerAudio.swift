import Foundation
import Testing

@testable import Analysis

/// The trackers' suites (ADR 0261), one test at a time. Each test synthesizes and analyzes
/// many seconds of audio without awaiting, so it holds one of the threads Swift Testing's
/// tests share until it ends; side by side they held them for two minutes, and the target's
/// async tests, `LibraryAnalysisTests` and `StagedOriginTests`, missed their deadlines.
@Suite(.serialized) struct TrackerTests {}

/// Generated tones for the trackers' tests (ADR 0261), mono at `rateHz`: band-limited
/// sawtooths, a resonant filter, and the live analyzer run over them a hop at a time.
enum TrackerAudio {
    static let rateHz = 44_100.0

    /// MIDI `key`'s frequency.
    static func hz(_ key: Double) -> Double { 440 * pow(2, (key - 69) / 12) }

    /// A band-limited sawtooth whose frequency at each second is `hz(seconds)`, at `gain`,
    /// for `seconds`: its partials summed up to 8 kHz, so nothing folds over.
    static func saw(seconds: Double, gain: Double, _ hz: (Double) -> Double) -> [Float] {
        let count = Int(seconds * rateHz)
        var samples = [Float](repeating: 0, count: count)
        var phase = 0.0
        for index in 0..<count {
            let frequency = hz(Double(index) / rateHz)
            phase += frequency / rateHz
            phase -= phase.rounded(.down)
            // sin(kθ) by the recurrence sin(kθ) = 2cos(θ)sin((k-1)θ) - sin((k-2)θ).
            let theta = 2 * .pi * phase
            let twoCos = 2 * cos(theta)
            var (before, now) = (0.0, sin(theta))
            var value = 0.0
            var partial = 1
            while Double(partial) * frequency < 8000 {
                value += now / Double(partial)
                (before, now) = (now, twoCos * now - before)
                partial += 1
            }
            samples[index] = Float(gain * value * 2 / .pi)
        }
        return samples
    }

    /// A sine at `hz(seconds)`.
    static func sine(seconds: Double, gain: Double, _ hz: (Double) -> Double) -> [Float] {
        let count = Int(seconds * rateHz)
        var samples = [Float](repeating: 0, count: count)
        var phase = 0.0
        for index in 0..<count {
            phase += hz(Double(index) / rateHz) / rateHz
            phase -= phase.rounded(.down)
            samples[index] = Float(gain * sin(2 * .pi * phase))
        }
        return samples
    }

    /// `samples` through a resonant two-pole low-pass whose cutoff at each second is
    /// `cutoff(seconds)`, at quality `q`: a Chamberlin state-variable filter, run twice a
    /// sample so it stays stable up to a few kHz.
    static func filtered(_ samples: [Float], q: Double, _ cutoff: (Double) -> Double) -> [Float] {
        var low = 0.0
        var band = 0.0
        return samples.indices.map { index in
            let f = min(0.85, 2 * sin(.pi * cutoff(Double(index) / rateHz) / rateHz))
            for _ in 0..<2 {
                low += f / 2 * band
                let high = Double(samples[index]) - low - band / q
                band += f / 2 * high
            }
            return Float(low)
        }
    }

    /// The first `seconds` of `samples`: the same as making them `seconds` long, since each
    /// generator here runs from the first sample on.
    static func first(_ seconds: Double, of samples: [Float]) -> [Float] {
        Array(samples.prefix(Int(seconds * rateHz)))
    }

    /// A held A major chord of three sawtooths, A3, C♯4 and E4, for 20 s: made once, for the
    /// melody's and the riff's tests.
    static let heldChord = mix(
        saw(seconds: 20, gain: 0.15) { _ in hz(57) },
        saw(seconds: 20, gain: 0.15) { _ in hz(61) },
        saw(seconds: 20, gain: 0.15) { _ in hz(64) })

    /// The sum of `parts`, as long as the longest.
    static func mix(_ parts: [Float]...) -> [Float] {
        var sum = [Float](repeating: 0, count: parts.map(\.count).max() ?? 0)
        for part in parts {
            for index in part.indices { sum[index] += part[index] }
        }
        return sum
    }

    /// The live analyzer over `samples`, `each` hearing its features and the time after
    /// each hop of `hop` samples.
    static func analyze(
        _ samples: [Float], hop: Int = StruckNotes.hopSamples,
        _ each: (_ seconds: Double, _ features: LiveFeatures) -> Void
    ) {
        let analyzer = LiveAnalyzer()
        samples.withUnsafeBufferPointer { all in
            var offset = 0
            while offset + hop <= all.count {
                analyzer.add(
                    UnsafeBufferPointer(rebasing: all[offset..<(offset + hop)]),
                    sampleRateHz: rateHz)
                offset += hop
                each(Double(offset) / rateHz, analyzer.features)
            }
        }
    }
}
