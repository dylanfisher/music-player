import Foundation
import Testing

@testable import Analysis

/// How open and how noisy a voice's sound is (`VoiceSound`, ADR 0660), on made-up sound through the
/// analyzer.
struct VoiceSoundTests {
    static let rate = 48_000.0

    /// A sung note at 165 Hz whose harmonics are loud round `formants`.
    static func note(_ formants: [Double]) -> (Int) -> Double {
        let f0 = 165.0
        let parts = (1...20).map { harmonic -> (Double, Double) in
            let hz = f0 * Double(harmonic)
            let loud = formants.enumerated().reduce(0.0) {
                $0 + exp(-pow((hz - $1.element) / 130, 2)) / Double($1.offset + 1)
            }
            return (hz, 0.02 / Double(harmonic) + loud)
        }
        return { at in
            0.15 * parts.reduce(0) { $0 + $1.1 * sin(2 * .pi * $1.0 * Double(at) / rate) }
        }
    }

    /// White noise, with its low end taken out as an "s" is unless `isEven`, as a snare's tail is.
    static func hiss(_ loud: Double, isEven: Bool = false) -> (Int) -> Double {
        var state: UInt64 = 7
        var last = (0.0, 0.0)
        return { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let white = Double(state >> 40) / Double(1 << 23) - 1
            // Differenced twice, which rises 12 dB an octave.
            let out = white - 2 * last.0 + last.1
            last = (white, last.0)
            return loud * (isEven ? white : out / 4)
        }
    }

    static func heard(
        seconds: Double = 0.6, _ sound: @escaping (Int) -> Double
    ) -> VocalFeatures.Open {
        let analyzer = LiveAnalyzer(trackers: false)
        let samples = (0..<Int(seconds * rate)).map { Float(sound($0)) }
        samples.withUnsafeBufferPointer { all in
            for start in stride(
                from: 0, to: all.count - LiveAnalyzer.hopSamples, by: LiveAnalyzer.hopSamples)
            {
                let hop = UnsafeBufferPointer(
                    rebasing: all[start..<start + LiveAnalyzer.hopSamples])
                analyzer.addStereo(left: hop, right: hop, sampleRateHz: rate)
            }
        }
        return analyzer.features.vocal.open
    }

    @Test func anOpenSoundAndANoisyOneReadApart() {
        let ah = Self.heard(Self.note([750, 1_200, 2_600]))
        let oo = Self.heard(Self.note([300, 800, 2_300]))
        let hum = Self.heard(Self.note([250]))
        let hiss = Self.heard(Self.hiss(0.3))
        #expect(ah.openness > 0.7 && ah.noise < 0.1, "ah \(ah)")
        #expect(oo.openness < ah.openness - 0.3 && oo.noise < 0.1, "oo \(oo)")
        #expect(hum.openness < 0.2 && hum.noise < 0.1, "hum \(hum)")
        #expect(hiss.noise > 0.7, "hiss \(hiss)")
        // A soft hiss over a sung note, as a hat's is, leaves the note a note.
        let (sung, hat) = (Self.note([750, 1_200, 2_600]), Self.hiss(0.05))
        let over = Self.heard { sung($0) + hat($0) }
        #expect(over.noise < 0.2 && over.openness > 0.6, "over \(over)")
    }

    /// A snare's tail holds a quarter of its power or more in the voice's band, where an "s" has hardly any.
    @Test func aDrumsNoiseIsNoSibilant() {
        let snare = Self.heard(Self.hiss(0.3, isEven: true))
        #expect(snare.noise < 0.4, "snare \(snare)")
    }

    /// A dark voice's own open sounds read as open once it has sung for some seconds.
    @Test func whatIsOpenFollowsTheVoice() {
        let (closed, open) = (Self.note([250]), Self.note([420, 800]))
        let first = Self.heard(open)
        let later = Self.heard(seconds: 8.6) { at in
            Double(at) < 8 * Self.rate ? closed(at) : open(at)
        }
        #expect(later.openness > first.openness + 0.15, "first \(first) later \(later)")
    }
}
