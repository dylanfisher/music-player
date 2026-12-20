import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The spectrum's percussive and harmonic parts (ADR 0463), on generated drums and chords.
@Suite struct SpectrumSplitTests {
    static let rateHz = TrackerAudio.rateHz
    static let beatSeconds = 0.5

    /// Each hop's power spectrum of `samples`, as the live analyzer takes it, and its parts as
    /// power, the parts moved back by the split's delay so each row is one window's.
    static func split(_ samples: [Float]) -> (
        power: [[Float]], percussive: [[Float]], harmonic: [[Float]]
    ) {
        let points = LiveAnalyzer.points
        let hop = LiveAnalyzer.hopSamples
        let fft = PowerSpectrum(points: points)
        let split = SpectrumSplit(
            bins: points / 2, binHz: rateHz / Double(points), hopSeconds: Double(hop) / rateHz)
        var power: [[Float]] = []
        var percussive: [[Float]] = []
        var harmonic: [[Float]] = []
        var row = [Float](repeating: 0, count: points / 2)
        samples.withUnsafeBufferPointer { all in
            var start = 0
            while start + points <= all.count {
                row.withUnsafeMutableBufferPointer {
                    fft.power(of: all.baseAddress! + start, into: $0.baseAddress!)
                }
                power.append(row.map { $0 / fft.fullScalePower })
                let magnitudes = row.map { ($0 / fft.fullScalePower).squareRoot() }
                magnitudes.withUnsafeBufferPointer { split.add($0) }
                percussive.append(split.percussive.map { $0 * $0 })
                harmonic.append(split.harmonic.map { $0 * $0 })
                start += hop
            }
        }
        let delay = split.delayFrames
        return (
            Array(power.dropLast(delay)), Array(percussive.dropFirst(delay)),
            Array(harmonic.dropFirst(delay))
        )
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
    /// percussive part keeps the kick's onset in the lows and loses most of the chord, and the
    /// harmonic part the reverse. Each is measured as its share of the two parts' power: the
    /// soft masks share a bin's magnitude, so the parts' powers sum to less than the bin's.
    @Test func aKickOverAHeldChordSplits() {
        let seconds = 8.0
        var drums = SongAudio(seconds: seconds)
        let kicks = stride(from: 1.0, to: seconds - 1, by: Self.beatSeconds).map { $0 }
        for at in kicks { drums.kick(at: at, gain: 0.6) }
        let parts = Self.split(
            TrackerAudio.mix(drums.samples, TrackerAudio.first(seconds, of: TrackerAudio.heldChord))
        )
        /// The percussive part's share of the parts' power in `rows` and `bins`.
        func percussiveShare(rows: [Int], bins: Range<Int>) -> Double {
            var percussive = 0.0
            var both = 0.0
            for row in rows {
                for bin in bins {
                    percussive += Double(parts.percussive[row][bin])
                    both += Double(parts.percussive[row][bin] + parts.harmonic[row][bin])
                }
            }
            return percussive / both
        }
        // The window whose end is a quarter past the kick, where its flux peaks.
        let points = Double(LiveAnalyzer.points) / Self.rateHz
        let onsets = kicks.map { Self.row(at: $0 - 0.75 * points) }
        // The chord alone: from 0.35 s after a kick, when it has fallen 38 dB, to the next.
        let between = kicks.flatMap { at in
            (Self.row(at: at + 0.35)..<Self.row(at: at + Self.beatSeconds - points)).map { $0 }
        }
        let lows = Self.bins(30, 150)
        let everything = 1..<(LiveAnalyzer.points / 2)
        let kick = percussiveShare(rows: onsets, bins: lows)
        let chord = percussiveShare(rows: between, bins: everything)
        print("split: percussive share of the kick's onsets' lows \(kick), of the chord \(chord)")
        #expect(kick > 0.9, "the kick's onsets' lows \(kick) percussive")
        #expect(chord < 0.15, "the chord \(chord) percussive")
    }

    /// Kicks on 1 and 3 and snares on 2 and 4 over the held bass and the chord, each snare
    /// with a thud at 80 Hz bled into its lows, as a kick drum's microphone hears it: with the
    /// split, fewer snares are heard as kicks within 30 ms (8 of 14, from 11), but the kicks
    /// over the held bass lose their lows to the harmonic part and only 8 of 14 are heard,
    /// from 13. With a bleed of 0.25 the split adds false kicks, 4 from none (ADR 0463).
    @Test func aSnareWithLowBleedAndTheSplit() {
        let bleed = 0.6
        let seconds = 16.0
        var drums = SongAudio(seconds: seconds)
        var kicks: [Double] = []
        var snares: [Double] = []
        for beat in 2..<Int(seconds / Self.beatSeconds) - 2 {
            let at = Double(beat) * Self.beatSeconds
            if beat % 2 == 0 {
                drums.kick(at: at, gain: 0.6)
                kicks.append(at)
            } else {
                drums.snare(at: at, gain: 0.5)
                drums.add(at: at, length: 0.3) { t in
                    bleed * exp(-t / 0.04) * sin(2 * .pi * 80 * t)
                }
                snares.append(at)
            }
        }
        let bass = TrackerAudio.first(seconds, of: DrumTrackerTests.bass)
        let samples = TrackerAudio.mix(
            drums.samples, bass, TrackerAudio.first(seconds, of: TrackerAudio.heldChord))
        func counts(_ splits: Bool) -> (onSnares: Int, kicksHeard: Int) {
            let run = TrackerRun(rateHz: Self.rateHz, splits: splits)
            samples.withUnsafeBufferPointer { run.add($0) }
            let lag = run.drumLagSeconds
            let heard = run.finish(beats: nil).filter {
                $0.drums.kickConfidence >= DrumReading.heard
            }.map { $0.seconds - lag }
            func near(_ times: [Double]) -> Int {
                times.filter { at in heard.contains { abs($0 - at) <= 0.03 } }.count
            }
            return (near(snares), near(kicks))
        }
        let off = counts(false)
        let on = counts(true)
        print(
            "split: of \(snares.count) snares, kicks within 30 ms off \(off.onSnares)"
                + " on \(on.onSnares); of \(kicks.count) kicks heard off \(off.kicksHeard)"
                + " on \(on.kicksHeard)")
        #expect(off.onSnares > snares.count / 2, "\(off.onSnares) of \(snares.count)")
        #expect(on.onSnares < off.onSnares, "\(on.onSnares) with the split")
        #expect(off.kicksHeard >= kicks.count - 1, "\(off.kicksHeard) of \(kicks.count)")
        withKnownIssue("the split hands a kick over a held bass to the harmonic part") {
            #expect(on.kicksHeard >= kicks.count - 1, "\(on.kicksHeard) of \(kicks.count)")
        }
    }

    /// Snares on every beat over the held chord: the chroma the map reads from the harmonic
    /// part gives A, C♯ and E more of the classes than the whole spectrum's, which the snares'
    /// noise spreads over all twelve: 0.76 from 0.74, a small gain, since the reader already
    /// drops a peak under a hundredth of the largest.
    @Test func theChromaReadsTheHarmonicPart() {
        let seconds = 8.0
        var drums = SongAudio(seconds: seconds)
        for at in stride(from: 0.5, to: seconds, by: Self.beatSeconds) {
            drums.snare(at: at, gain: 0.8)
        }
        let samples = TrackerAudio.mix(
            drums.samples, TrackerAudio.first(seconds, of: TrackerAudio.heldChord))
        func chordShare(_ splits: Bool) -> Float {
            let reader = ChromaReader(rateHz: Self.rateHz, splits: splits)
            var shares: [Float] = []
            samples.withUnsafeBufferPointer { all in
                var start = 0
                while start + LiveAnalyzer.hopSamples <= all.count {
                    let hop = UnsafeBufferPointer(
                        rebasing: all[start..<(start + LiveAnalyzer.hopSamples)])
                    if reader.add(hop), start > Int(Self.rateHz) {
                        // A, C♯ and E: 9, 1 and 4 from C.
                        shares.append(reader.chroma[9] + reader.chroma[1] + reader.chroma[4])
                    }
                    start += LiveAnalyzer.hopSamples
                }
            }
            return shares.reduce(0, +) / Float(shares.count)
        }
        let whole = chordShare(false)
        let harmonic = chordShare(true)
        print("split: the chord's share of the chroma \(whole), harmonic \(harmonic)")
        #expect(harmonic > whole + 0.01, "\(harmonic) from \(whole)")
    }

    /// The map's pass on a generated 4-minute track, with the split off and on: the song's
    /// map and the trackers' run, each timed. Runs only with `ANALYSIS_PERF` set.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["ANALYSIS_PERF"] != nil))
    func measureTheMapsPassWithTheSplit() {
        let seconds = 240.0
        var audio = SongAudio(seconds: seconds)
        let bars = Int(seconds / 2)
        audio.drums(bars: 0..<bars, bpm: 120, kick: [0, 8], snare: [4, 12], hat: [2, 6, 10, 14])
        audio.pad(from: 0, to: seconds, gain: 0.3)
        let samples = audio.samples
        for splits in [false, true] {
            var start = steadySeconds()
            let builder = SongMapBuilder(rateHz: Self.rateHz, splits: splits)
            samples.withUnsafeBufferPointer { builder.add($0) }
            _ = builder.finish(durationSeconds: seconds)
            let map = steadySeconds() - start
            start = steadySeconds()
            _ = TrackerRun.readings(of: samples, rateHz: Self.rateHz, splits: splits)
            let trackers = steadySeconds() - start
            print(
                String(
                    format: "split %@: map %.2f s, trackers %.2f s", splits ? "on" : "off", map,
                    trackers))
        }
    }
}
