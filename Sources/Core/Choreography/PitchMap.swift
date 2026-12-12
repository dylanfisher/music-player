import Analysis
import Foundation
import simd

/// The one meaning of pitch in the picture (99u2): a key's place on the frame, low keys left
/// and low, high keys right and high, and a pitch class's hue on the circle of fifths. Pitch
/// goes with height for most listeners (Evans and Treisman 2010), so height rises with the key
/// and nothing scatters it. `Melody`, `KeyHue` and `PianoKeys` read it. Values in, values out.
enum PitchMap {
    /// How far across the frame the lowest and highest keys sit, as a share of its half
    /// width, and how far down and up, of its half height.
    static let across: Float = 0.85
    static let height: Float = 0.45

    /// Where `key`, a MIDI number, sits, each from -1 to 1 across and up the frame; keys
    /// outside `LiveFeatures.noteKeys` sit at its ends.
    static func place(of key: Float) -> SIMD2<Float> {
        let side = side(of: key)
        return SIMD2(across * side, height * side)
    }

    /// Where `key` sits on the diagonal, -1 for the lowest of `LiveFeatures.noteKeys` and
    /// below to 1 for the highest and above.
    static func side(of key: Float) -> Float {
        let range = LiveFeatures.noteKeys
        let share =
            (key - Float(range.lowerBound)) / Float(range.upperBound - range.lowerBound)
        return 2 * min(max(share, 0), 1) - 1
    }

    /// The MIDI key of the synth tracker's motif at `frequency`, its pitch log-scaled from
    /// 150 Hz to 5 kHz as 0 to 1.
    static func key(ofMotifFrequency frequency: Float) -> Float {
        key(ofFrequency: 150 * pow(5000 / 150, frequency))
    }

    /// The MIDI key at `hertz`, A4 at 440 Hz.
    static func key(ofFrequency hertz: Float) -> Float {
        69 + 12 * log2(hertz / 440)
    }

    /// The pitch class of `key`, a MIDI number, 0 for C to 11 for B.
    static func pitchClass(of key: Float) -> Int {
        let note = Int(key.rounded())
        return (note % 12 + 12) % 12
    }

    /// The hue of `pitchClass`, 0 for C to 11 for B, 0 to 1 around the wheel: each fifth a
    /// twelfth on, so notes a fifth apart, which sound close, are close in hue and a semitone
    /// is far.
    static func hue(ofClass pitchClass: Int) -> Float {
        Float(pitchClass * 7 % 12) / 12
    }

    /// The hue of `key`, a MIDI number, by its pitch class.
    static func hue(ofKey key: Float) -> Float {
        hue(ofClass: pitchClass(of: key))
    }
}
