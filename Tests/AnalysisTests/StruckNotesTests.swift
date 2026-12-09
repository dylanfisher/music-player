import Foundation
import Testing

@testable import Analysis

/// Struck notes and how piano-like a track is (ADR 0253).
@Suite struct StruckNotesTests {
    static let rate = 44_100.0

    /// Notes as a piano strikes them: six partials, each fainter, a sharp attack and an
    /// exponential decay, each `(seconds, key, loudness)`, over `seconds`.
    static func piano(_ notes: [(Double, Int, Float)], seconds: Double) -> [Float] {
        var samples = [Float](repeating: 0, count: Int(seconds * rate))
        for (start, key, loudness) in notes {
            let hz = StruckNotes.hz(key)
            let first = Int(start * rate)
            for index in first..<min(first + Int(2.5 * rate), samples.count) {
                let t = Double(index - first) / rate
                let envelope = min(t / 0.003, 1) * exp(-t / 0.6)
                var sum = 0.0
                for partial in 1...6 where hz * Double(partial) < rate / 2 {
                    sum += sin(2 * .pi * hz * Double(partial) * t) / Double(partial)
                }
                samples[index] += loudness * Float(0.15 * envelope * sum)
            }
        }
        return samples
    }

    /// Runs `samples` through a `StruckNotes` that keeps what it heard, with the confidence
    /// at the end.
    static func hear(_ samples: [Float]) -> (StruckNotes, Float) {
        let notes = StruckNotes()
        notes.configure(rate)
        notes.heard = []
        samples.withUnsafeBufferPointer { notes.add($0.baseAddress!, count: $0.count) }
        return (notes, notes.confidence)
    }

    /// A melody of struck notes over four octaves, some an octave or a twelfth over one still
    /// ringing: each note heard once, at its key, within 80 ms of its strike, the louder ones stronger, and none of their partials heard
    /// as notes; and the track reads as piano-like.
    @Test func eachStruckNoteIsHeardAtItsKey() {
        let keys = [45, 57, 64, 69, 52, 76, 60, 84, 48, 74, 67, 55]
        var played: [(Double, Int, Float)] = []
        for round in 0..<3 {
            for (index, key) in keys.enumerated() {
                played.append(
                    (Double(round * keys.count + index) * 0.35 + 0.2, key, index % 2 == 0 ? 1 : 0.4)
                )
            }
        }
        let (notes, confidence) = Self.hear(Self.piano(played, seconds: 14))
        let heard = notes.heard ?? []
        #expect(heard.count == played.count, "heard \(heard.map(\.key))")
        for (index, (start, key, loudness)) in played.enumerated() where index < heard.count {
            #expect(heard[index].key == key, "note \(index): \(heard[index].key), not \(key)")
            #expect(
                heard[index].seconds - start < 0.08 && heard[index].seconds > start,
                "note \(index) at \(heard[index].seconds), struck \(start)")
            if index > 0 && loudness == 1 {
                #expect(
                    heard[index].strength > heard[index - 1].strength, "note \(index) no stronger")
            }
        }
        #expect(confidence > 0.7, "confidence \(confidence)")
    }

    /// A held chord, steady noise and a beat of noise bursts strike nothing piano-like.
    @Test func heldTonesAndNoiseAreNotPiano() {
        var random = SystemRandomNumberGenerator()
        let length = Int(12 * Self.rate)
        let chord = (0..<length).map { index -> Float in
            let t = Double(index) / Self.rate
            return Float(
                0.1 * (sin(2 * .pi * 220 * t) + sin(2 * .pi * 277.2 * t) + sin(2 * .pi * 329.6 * t))
            )
        }
        let noise = (0..<length).map { _ in Float.random(in: -0.2...0.2, using: &random) }
        let bursts = (0..<length).map { index -> Float in
            index % Int(Self.rate / 4) < 2000 ? Float.random(in: -0.5...0.5, using: &random) : 0
        }
        for (name, samples) in [("chord", chord), ("noise", noise), ("bursts", bursts)] {
            let (_, confidence) = Self.hear(samples)
            #expect(confidence < 0.2, "\(name): confidence \(confidence)")
        }
    }
}
