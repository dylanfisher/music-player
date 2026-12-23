import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The spectrum's harmonic part (ADR 0481), on a generated kick and chord.
@Suite struct SpectrumSplitTests {
    static let rateHz = TrackerAudio.rateHz
    static let beatSeconds = 0.5

    /// Each hop's magnitude spectrum of `samples`, as the live analyzer takes it, and its
    /// harmonic part, a row a window.
    static func split(_ samples: [Float]) -> (whole: [[Float]], harmonic: [[Float]]) {
        let points = LiveAnalyzer.points
        let hop = LiveAnalyzer.hopSamples
        let fft = PowerSpectrum(points: points)
        let split = SpectrumSplit(
            bins: points / 2, binHz: rateHz / Double(points), hopSeconds: Double(hop) / rateHz,
            seconds: VoiceHold.splitSeconds)
        var whole: [[Float]] = []
        var harmonic: [[Float]] = []
        var row = [Float](repeating: 0, count: points / 2)
        samples.withUnsafeBufferPointer { all in
            var start = 0
            while start + points <= all.count {
                row.withUnsafeMutableBufferPointer {
                    fft.power(of: all.baseAddress! + start, into: $0.baseAddress!)
                }
                whole.append(row.map { ($0 / fft.fullScalePower).squareRoot() })
                whole[whole.count - 1].withUnsafeBufferPointer { split.add($0) }
                harmonic.append(split.harmonic)
                start += hop
            }
        }
        return (whole, harmonic)
    }

    /// The window starting at `seconds`' row.
    static func row(at seconds: Double) -> Int {
        Int((seconds * rateHz / Double(LiveAnalyzer.hopSamples)).rounded())
    }

    /// The bins from `low` to `high` Hz.
    static func bins(_ low: Double, _ high: Double) -> Range<Int> {
        let binHz = rateHz / Double(LiveAnalyzer.points)
        return Int((low / binHz).rounded())..<Int((high / binHz).rounded()) + 1
    }

    /// A kick on each beat over a held A major chord of sawtooths, A3, C♯4 and E4: the
    /// harmonic part keeps most of the chord and drops the kick's onset in the lows. Each is
    /// the kept share of the magnitude: 0.67 of the chord, whose bins between the partials the
    /// mask halves, and under 0.001 of the kick.
    @Test func theHarmonicPartKeepsAChordAndDropsAKick() {
        let seconds = 8.0
        var drums = SongAudio(seconds: seconds)
        let kicks = stride(from: 1.0, to: seconds - 1, by: Self.beatSeconds).map { $0 }
        for at in kicks { drums.kick(at: at, gain: 0.6) }
        let parts = Self.split(
            TrackerAudio.mix(drums.samples, TrackerAudio.first(seconds, of: TrackerAudio.heldChord))
        )
        /// The share of the magnitude in `rows` and `bins` that is harmonic.
        func harmonicShare(rows: [Int], bins: Range<Int>) -> Double {
            var harmonic = 0.0
            var whole = 0.0
            for row in rows {
                for bin in bins {
                    harmonic += Double(parts.harmonic[row][bin])
                    whole += Double(parts.whole[row][bin])
                }
            }
            return harmonic / whole
        }
        // The window whose end is a quarter past the kick, where its flux peaks.
        let points = Double(LiveAnalyzer.points) / Self.rateHz
        let onsets = kicks.map { Self.row(at: $0 - 0.75 * points) }
        // The chord alone: from 0.35 s after a kick, when it has fallen 38 dB, to the next.
        let between = kicks.flatMap { at in
            (Self.row(at: at + 0.35)..<Self.row(at: at + Self.beatSeconds - points)).map { $0 }
        }
        let kick = harmonicShare(rows: onsets, bins: Self.bins(30, 150))
        let chord = harmonicShare(rows: between, bins: 1..<(LiveAnalyzer.points / 2))
        print("split: harmonic share of the kick's onsets' lows \(kick), of the chord \(chord)")
        #expect(kick < 0.05, "the kick's onsets' lows \(kick) harmonic")
        #expect(chord > 0.6, "the chord \(chord) harmonic")
    }
}
