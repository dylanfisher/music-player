import Foundation
import Testing

@testable import Analysis

/// The riff's two numbers (ADR 0261), on generated sawtooth figures at 120 BPM.
@Suite struct RiffTrackerTests {
    static let beatSeconds = 0.5

    /// A figure of sixteenths, `steps` semitones over a root, the root moving through `roots`
    /// every `changeBeats` beats.
    static func figure(
        _ steps: [Double], roots: [Double], changeBeats: Double, seconds: Double
    ) -> [Float] {
        TrackerAudio.saw(seconds: seconds, gain: 0.2) { time in
            let sixteenth = Int(time / (beatSeconds / 4))
            let root = roots[Int(time / (changeBeats * beatSeconds)) % roots.count]
            return TrackerAudio.hz(root + steps[sixteenth % steps.count])
        }
    }

    /// The riff over `samples`, each hop's reading with the beat it was at; with `beats`
    /// false it hears no beat.
    static func run(_ samples: [Float], beats: Bool = true) -> [(beat: Double, RiffReading)] {
        var riff = RiffTracker()
        var made: [(Double, RiffReading)] = []
        let lag = TrackerRun(rateHz: TrackerAudio.rateHz).melodyLagSeconds
        TrackerAudio.analyze(samples) { seconds, features in
            let beat = (seconds - lag) / beatSeconds
            let reading = riff.advance(
                melody: features.melody, chroma: features.pitchClasses,
                beat: beats ? BeatTime(beat: beat, beatSeconds: beatSeconds) : nil,
                seconds: seconds - lag)
            made.append((beat, reading))
        }
        return made
    }

    /// A hash of every hop's beat and reading, each field's exact bits, in order (FNV-1a).
    static func digest(_ readings: [(beat: Double, RiffReading)]) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ value: UInt64) {
            for shift in stride(from: 0, to: 64, by: 8) {
                hash = (hash ^ ((value >> UInt64(shift)) & 0xff)) &* 0x100_0000_01b3
            }
        }
        for (beat, reading) in readings {
            mix(beat.bitPattern)
            mix(UInt64(reading.figureBeats.bitPattern))
            mix(UInt64(reading.figureConfidence.bitPattern))
            mix(UInt64(reading.changeBeats.bitPattern))
            mix(UInt64(reading.changeConfidence.bitPattern))
            mix(reading.changed ? 1 : 0)
            mix(reading.onset ? 1 : 0)
            mix(reading.inSeconds ? 1 : 0)
        }
        return hash
    }

    /// The readings are the same to the bit as they were when the tracker compared every pair
    /// of steps afresh each step: `expected` were taken from that code, by running this test
    /// on it and printing `digest` for each signal, before the tracker cached its matches.
    @Test func theReadingsKeepTheirExactValues() {
        let signals: [(String, [Float], Bool, UInt64)] = [
            (
                "changing",
                Self.figure([0, 3, 7, 12], roots: [57, 60, 55, 62], changeBeats: 4, seconds: 40),
                true,
                7_012_801_687_876_916_597
            ),
            (
                "steady",
                Self.figure([0, 3, 7, 12, 15, 12, 7, 3], roots: [57], changeBeats: 4, seconds: 20),
                true,
                3_090_564_112_724_570_145
            ),
            (
                "seconds",
                Self.figure([0, 3, 7, 12], roots: [57, 60], changeBeats: 4, seconds: 30), false,
                2_915_423_509_445_357_571
            ),
        ]
        for (name, samples, beats, expected) in signals {
            let digest = Self.digest(Self.run(samples, beats: beats))
            #expect(digest == expected, "\(name)")
        }
    }

    /// A one-beat figure moved to a new root every 4 beats: the figure is 1 beat and it
    /// changes every 4, each trusted only after three of its cycles.
    @Test func aFigureThatChangesEveryFourBeats() {
        let readings = Self.run(
            Self.figure([0, 3, 7, 12], roots: [57, 60, 55, 62], changeBeats: 4, seconds: 40))
        let early = readings.filter { $0.beat < 2.5 }
        #expect(early.allSatisfy { $0.1.figureConfidence == 0 })
        #expect(readings.filter { $0.beat < 11.5 }.allSatisfy { $0.1.changeConfidence == 0 })
        let late = readings.filter { $0.beat > 30 }.map(\.1)
        let right = late.filter { $0.figureBeats == 1 && $0.changeBeats == 4 }
        #expect(Double(right.count) >= 0.9 * Double(late.count), "\(late.last as Any)")
        #expect(late.last!.figureConfidence >= 0.5 && late.last!.changeConfidence >= 0.5)
        // One change a cycle of 4 beats.
        let changes = readings.filter { $0.beat > 30 && $0.1.changed }.count
        let cycles = (readings.last!.beat - 30) / 4
        #expect(abs(Double(changes) - cycles) <= 2, "\(changes) changes in \(cycles) cycles")
    }

    /// A two-beat figure that never changes: the figure is 2 beats, with no change.
    @Test func aFigureThatNeverChanges() {
        let readings = Self.run(
            Self.figure([0, 3, 7, 12, 15, 12, 7, 3], roots: [57], changeBeats: 4, seconds: 20))
        let last = readings.last!.1
        #expect(last.figureBeats == 2 && last.figureConfidence >= 0.5, "\(last)")
        #expect(last.changeBeats == 0 && last.changeConfidence == 0)
    }

    /// With no beat it counts in half seconds.
    @Test func withNoBeatItCountsInSeconds() {
        let readings = Self.run(
            Self.figure([0, 3, 7, 12], roots: [57, 60], changeBeats: 4, seconds: 30),
            beats: false)
        let last = readings.last!.1
        #expect(last.inSeconds)
        #expect(last.figureBeats == 1 && last.changeBeats == 4, "\(last)")
    }

    /// A four-beat figure of sixteenths in one key over a held pad of its chord: every two
    /// steps share the key, so only the four-beat lag stands out, and the figure is 4 beats.
    @Test func aFourBeatFigureOverAPadIsFourBeats() {
        let steps: [Double] = [0, 4, 7, 12, 7, 4, 2, 4, 9, 7, 4, 0, 2, -1, 0, 4]
        let figure = TrackerAudio.saw(seconds: 40, gain: 0.2) { time in
            TrackerAudio.hz(57 + steps[Int(time / (Self.beatSeconds / 4)) % steps.count])
        }
        let pad = TrackerAudio.mix(
            TrackerAudio.saw(seconds: 40, gain: 0.08) { _ in TrackerAudio.hz(45) },
            TrackerAudio.saw(seconds: 40, gain: 0.08) { _ in TrackerAudio.hz(52) },
            TrackerAudio.saw(seconds: 40, gain: 0.08) { _ in TrackerAudio.hz(61) })
        let late = Self.run(TrackerAudio.mix(figure, pad)).filter { $0.beat > 30 }.map(\.1)
        let right = late.filter { $0.figureBeats == 4 && $0.figureConfidence >= 0.5 }
        #expect(Double(right.count) >= 0.9 * Double(late.count), "\(late.last as Any)")
    }

    /// A held chord is no figure: every step is like the one before.
    @Test func aHeldChordIsNoFigure() {
        let readings = Self.run(TrackerAudio.heldChord).filter { $0.beat > 8 }
        #expect(
            readings.allSatisfy { $0.1.figureConfidence < 0.2 },
            "\(readings.map(\.1.figureConfidence).max()!)")
    }

    /// A seek back starts the riff over: from the hop it lands on it reads nothing, not
    /// the figure it read before, until it has heard three cycles again. Melody readings
    /// as values: a one-beat figure of four notes, each a sixteenth, a hop every 5 ms.
    @Test func aSeekBackReadsNothingUntilItHearsTheFigureAgain() {
        var riff = RiffTracker()
        let keys: [Float] = [57, 60, 64, 69]
        func hear(_ beat: Double) -> RiffReading {
            let key = keys[Int(beat * 4) % keys.count]
            var chroma = SIMD16<Float>.zero
            chroma[Int(key) % 12] = 1
            return riff.advance(
                melody: MelodyReading(key: key, confidence: 0.8), chroma: chroma,
                beat: BeatTime(beat: beat, beatSeconds: Self.beatSeconds),
                seconds: beat * Self.beatSeconds)
        }
        var beat = 0.0
        var before = RiffReading.none
        while beat < 20 {
            before = hear(beat)
            beat += 0.01
        }
        #expect(before.figureBeats == 1 && before.figureConfidence >= 0.5, "\(before)")
        // Back to beat 4: each hop of that sixteenth, and every one until three cycles
        // are heard, reads nothing.
        beat = 4.01
        var after: [RiffReading] = []
        while beat < 6 {
            after.append(hear(beat))
            beat += 0.01
        }
        #expect(after.allSatisfy { $0 == .none }, "\(after.first as Any)")
    }
}
