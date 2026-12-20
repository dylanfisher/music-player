import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The flock brightening and hardening as an acid line's filter opens (`AcidRise`, ADR 0465).
struct AcidRiseTests {
    /// The rise over 8 s of a resonant line whose filter sweeps from `from` to `to`, a sample
    /// a second, at Acid Rise `lever`, and the light and white-hot threshold at its end.
    static func sweep(from: Float, to: Float, lever: Float = 1)
        -> (rises: [Float], light: Float, whiteHot: Float)
    {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidSweepVelocity = (to - from) / 8 / 0.65
        var rises: [Float] = []
        for index in 0..<(8 * 60) {
            synth.acidFrequency = from + (to - from) * Float(index) / (8 * 60)
            acid.step(synth, lever: lever, dt: 1.0 / 60)
            if index % 60 == 59 { rises.append(acid.rise) }
        }
        var direction = Direction(base: TuningValues())
        acid.apply(to: &direction)
        return (rises, direction.light, direction.whiteHot)
    }

    /// The rise climbs with a rising sweep, falls with a falling one, and lifts the light and
    /// lowers the white-hot threshold as it does.
    @Test func theRiseFollowsTheSweep() {
        let still = Direction(base: TuningValues())
        let up = Self.sweep(from: 0.1, to: 0.9)
        let down = Self.sweep(from: 0.9, to: 0.1)
        #expect(zip(up.rises, up.rises.dropFirst()).allSatisfy { $1 > $0 })
        #expect(zip(down.rises.dropFirst(), down.rises.dropFirst(2)).allSatisfy { $1 < $0 })
        #expect(up.rises.last! > 0.8 && down.rises.last! < 0.2)
        #expect(up.light > still.light * 1.3 && up.whiteHot < still.whiteHot - 0.1)
    }

    /// At Acid Rise 0, or with no resonance to hear, nothing moves.
    @Test func atZeroOrWithNoLineNothingMoves() {
        let still = Direction(base: TuningValues())
        let off = Self.sweep(from: 0.1, to: 0.9, lever: 0)
        #expect(off.rises.allSatisfy { $0 == 0 })
        #expect(off.light == still.light && off.whiteHot == still.whiteHot)
        var synth = SynthFeatures.zero
        synth.acidFrequency = 0.9
        #expect(AcidRise.target(synth, lever: 1) == 0)
    }
}
