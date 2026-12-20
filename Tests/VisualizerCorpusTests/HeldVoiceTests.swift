import Foundation
import Testing

@testable import Analysis
@testable import Fixtures
@testable import VisualizerCorpus

/// Holding the voice on a real mix (ADR 0481), on a generated one: a sung line in the centre
/// over a four-on-the-floor kick, a snare and hats, all centred, with a voice layer present
/// where the line is sung.
struct HeldVoiceTests {
    static let rate = 48_000.0
    static let fps = CorpusRun.framesPerSecond
    /// Drums alone to 4 s, the line over them to 16 s, drums alone to 20 s.
    static let sung = 4.0..<16.0
    static let seconds = 20.0

    /// The kick on every beat at 124 BPM, the snare on two and four, the hats on every
    /// sixteenth, at `drums` times their level; the line sung inside `sung`, its notes
    /// changing each beat, with vibrato and syllables.
    static func mix(drums: Double) -> [Float] {
        let beat = 60 / 124.0
        let notes = [330.0, 294, 262, 294, 392, 330]
        let weights: [Double] = [0.45, 0.70, 0.55, 0.40, 0.28, 0.18]
        var noise = SplitMix64(seed: 11)
        var phase = 0.0
        return (0..<Int(seconds * rate)).map { index in
            let t = Double(index) / rate
            let intoBeat = t.truncatingRemainder(dividingBy: beat)
            let beats = Int(t / beat)
            let hiss = Double(Int64(bitPattern: noise.next())) / Double(Int64.max)
            let kick =
                sin(2 * .pi * (50 + 90 * exp(-intoBeat * 30)) * intoBeat)
                * exp(-intoBeat * 12)
            let snare =
                beats % 2 == 1
                ? (0.6 * hiss + 0.4 * sin(2 * .pi * 190 * intoBeat)) * exp(-intoBeat * 20) : 0
            let intoSixteenth = intoBeat.truncatingRemainder(dividingBy: beat / 4)
            let hat = hiss * exp(-intoSixteenth * 70)
            var voice = 0.0
            if sung.contains(t) {
                let f0 =
                    notes[beats % notes.count] * pow(2, 0.3 * sin(2 * .pi * 5.5 * t) / 12)
                phase += 2 * .pi * f0 / rate
                for (harmonic, weight) in weights.enumerated() {
                    voice += weight * sin(phase * Double(harmonic + 1))
                }
                voice *= 0.7 + 0.3 * sin(2 * .pi * 4.5 * t)
            }
            return Float(0.22 * voice + drums * (0.6 * kick + 0.35 * snare + 0.18 * hat))
        }
    }

    /// The detector's confidence each frame over `samples`, in the centre, on the harmonic
    /// part if `splits`.
    static func confidences(_ samples: [Float], splits: Bool) -> [Float] {
        let analyzer = LiveAnalyzer(trackers: false, splitsVoice: splits)
        let step = Int(rate / fps)
        var confidences: [Float] = []
        samples.withUnsafeBufferPointer { all in
            var offset = 0
            while offset + step <= all.count {
                let frame = UnsafeBufferPointer(rebasing: all[offset..<offset + step])
                analyzer.addStereo(left: frame, right: frame, sampleRateHz: rate)
                confidences.append(analyzer.features.vocal.confidence)
                offset += step
            }
        }
        return confidences
    }

    static let layer = SoundLayers.Layer(
        reader: .musicUnderstanding, strength: Data(repeating: 200, count: Int(seconds)),
        present: [SoundLayers.Stretch(startSeconds: sung.lowerBound, endSeconds: sung.upperBound)])

    /// With the switch on, the figure holds the line through drums three times their level for
    /// clearly more of the layer's seconds than with it off (91% from 0), and the drums alone,
    /// outside the layer, are never held. The split alone, and the thresholds alone, each hold
    /// more too.
    @Test func theSwitchHoldsTheLineThroughTheDrums() {
        let mix = Self.mix(drums: 3)
        let before = Self.confidences(mix, splits: false)
        let after = Self.confidences(mix, splits: true)
        func held(_ confidences: [Float], lowers: Bool) -> HeldVoice.Share {
            HeldVoice.share(
                confidences, framesPerSecond: Self.fps, voice: Self.layer, lowers: lowers)
        }
        let off = held(before, lowers: false)
        let on = held(after, lowers: true)
        let splitOnly = held(after, lowers: false)
        let lowerOnly = held(before, lowers: true)
        print(
            "held voice: off \(off.inside!), split only \(splitOnly.inside!), lowered only "
                + "\(lowerOnly.inside!), on \(on.inside!); outside off \(off.outside!), on "
                + "\(on.outside!)")
        #expect(on.inside! > off.inside! + 0.5, "on \(on.inside!), off \(off.inside!)")
        #expect(splitOnly.inside! > off.inside!)
        #expect(lowerOnly.inside! > off.inside!)
        let intro = Int(Self.sung.lowerBound * Self.fps)
        let drumsAlone = HeldVoice.share(
            Array(after[..<intro]), framesPerSecond: Self.fps, voice: Self.layer, lowers: true)
        #expect(drumsAlone.heldAbsent == 0 && drumsAlone.absent == intro)
    }
}
