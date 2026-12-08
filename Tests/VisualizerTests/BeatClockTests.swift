import Foundation
import Testing

@testable import Visualizer

/// The beat clock (ADR 0246), fed low onsets the way the analysis gives them: 1 at the frame
/// of an onset, decaying after it.
@Suite struct BeatClockTests {
    static let fps: Float = 120

    /// A seeded jitter of up to `most` seconds either way, the same every run.
    static func jitter(_ index: Int, most: Float) -> Float {
        var x = UInt32(truncatingIfNeeded: index &+ 1) &* 0x9E37_79B9
        x ^= x >> 15
        x &*= 0x85EB_CA6B
        x ^= x >> 13
        return (Float(x) / 4_294_967_296 * 2 - 1) * most
    }

    /// Runs `clock` over `onsets`, times in seconds, until `seconds`, and gives the times at
    /// which beats began.
    static func run(
        _ clock: inout BeatClock, onsets: [Float], until seconds: Float,
        from start: Float = 0, isTapped: Bool = true
    ) -> [Float] {
        var began: [Float] = []
        var next = onsets.firstIndex { $0 >= start } ?? onsets.count
        var pulse: Float = 0
        var frame = Int((start * fps).rounded())
        while Float(frame) / fps < seconds {
            let time = Float(frame) / fps
            pulse *= exp(-1 / (fps * 0.15))
            while next < onsets.count && onsets[next] <= time {
                pulse = 1
                next += 1
            }
            if clock.advance(lowOnset: pulse, isTapped: isTapped, dt: 1 / fps) {
                began.append(time)
            }
            frame += 1
        }
        return began
    }

    /// Onsets at `bpm` for `beats` beats from `start`, jittered by up to 8 ms, with the
    /// beats in `missing` left out.
    static func kicks(bpm: Float, beats: Int, from start: Float = 0, missing: Set<Int> = [])
        -> [Float]
    {
        (0..<beats).filter { !missing.contains($0) }.map {
            start + Float($0) * 60 / bpm + jitter($0, most: 0.008)
        }
    }

    @Test(arguments: [100, 120, 128, 140, 174] as [Float])
    func itFindsTheTempoThroughJitterAndAMissedBeat(_ bpm: Float) {
        var clock = BeatClock()
        let beat = 60 / bpm
        let onsets = Self.kicks(bpm: bpm, beats: 40, missing: [6, 23])
        let began = Self.run(&clock, onsets: onsets, until: 40 * beat)
        #expect(clock.isLocked)
        #expect(abs(clock.bpm - bpm) < bpm * 0.01, "found \(clock.bpm) for \(bpm)")
        // Over the last 16 beats, one began within a tenth of a beat of each kick, the missed
        // one included, and no others.
        let late = began.filter { $0 > 24 * beat - beat / 2 }
        #expect(late.count == 16, "\(late.count) beats began in the last 16")
        for index in 24..<40 {
            let kick = Float(index) * beat
            #expect(late.contains { abs($0 - kick) < beat / 10 }, "no beat at kick \(index)")
        }
    }

    @Test func itKeepsCountingThroughABreakdown() {
        var clock = BeatClock()
        let bpm: Float = 128
        let beat = 60 / bpm
        let onsets =
            Self.kicks(bpm: bpm, beats: 16)
            + Self.kicks(bpm: bpm, beats: 16, from: 48 * beat)
        let began = Self.run(&clock, onsets: onsets, until: 64 * beat - beat / 2)
        #expect(clock.isLocked)
        #expect(abs(clock.bpm - bpm) < bpm * 0.01, "\(clock.bpm)")
        // The breakdown's 32 beats counted with no kick, and the drop landed on a beat.
        let breakdown = began.filter { $0 > 16 * beat - beat / 2 && $0 < 48 * beat - beat / 2 }
        #expect(breakdown.count == 32, "\(breakdown.count) beats in the breakdown")
        #expect(began.contains { abs($0 - 48 * beat) < beat / 10 })
    }

    @Test func withNoSteadyTempoEachOnsetIsABeat() {
        var clock = BeatClock()
        var onsets: [Float] = []
        var time: Float = 0.2
        for index in 0..<40 {
            onsets.append(time)
            // Between 0.35 and 1.25 s apart.
            time += 0.8 + Self.jitter(index * 7 + 3, most: 0.45)
        }
        let began = Self.run(&clock, onsets: onsets, until: time)
        let onBeat = onsets.filter { onset in began.contains { abs($0 - onset) < 0.01 } }
        #expect(
            onBeat.count >= 30,
            "\(onBeat.count) of \(onsets.count) onsets began beats, locked \(clock.isLocked)")
    }

    @Test func withNothingTappedItRunsAt120() {
        var clock = BeatClock()
        let began = Self.run(&clock, onsets: [], until: 10, isTapped: false)
        #expect(!clock.isLocked)
        #expect(clock.bpm == 120)
        #expect(began.count == 20 || began.count == 19, "\(began.count)")
    }

    @Test func aDropMovesTheCountToAPhrase() {
        var clock = BeatClock()
        _ = Self.run(&clock, onsets: [], until: 2.6, isTapped: false)
        #expect(clock.beats == 5)
        // Just after a beat began, the beat now becomes the downbeat.
        let becameDownbeat = clock.align(to: 16)
        #expect(becameDownbeat)
        #expect(clock.beats == 16)
        var later = clock
        _ = Self.run(&later, onsets: [], until: 3.4, from: 2.6, isTapped: false)
        // Just before one begins, the one to come does.
        let laterBecameDownbeat = later.align(to: 16)
        #expect(!laterBecameDownbeat)
        #expect(later.beats == 31)
    }
}
