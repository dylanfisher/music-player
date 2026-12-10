import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// A piano's struck notes as glints (ADR 0253).
@Suite struct PianoKeysTests {
    /// Two notes, a low one soft and a high one hard, at a piano confidence of `piano`.
    static func heard(piano: Float) -> LiveFeatures {
        LiveFeatures(
            bands: .zero, level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(84, 1, 40, 0.5, 0, 0, 0, 0), piano: piano)
    }

    /// The glints come in only once the track has sounded piano-like for a while, and go once
    /// it hasn't; a low key glints left of a high one, a hard note brighter; 0 turns them off.
    @Test func glintsComeInWhileThePianoHoldsAndSitByPitch() {
        var keys = PianoKeys()
        let dt: Float = 1.0 / 60
        func run(_ seconds: Float, piano: Float, amount: Float = 1) -> SIMD16<Float> {
            var glints = SIMD16<Float>.zero
            for _ in 0..<Int(seconds / dt) {
                glints = keys.step(Self.heard(piano: piano), dt: dt, amount: amount)
            }
            return glints
        }
        #expect(run(PianoKeys.enterSeconds * 0.9, piano: 0.9)[2] == 0, "in before it held")
        let glints = run(PianoKeys.enterSeconds + 4 * PianoKeys.fadeSeconds, piano: 0.9)
        #expect(glints[2] > 0.9, "the hard note's light \(glints[2])")
        #expect(glints[6] > 0 && glints[6] < 0.5 * glints[2], "the soft note's light \(glints[6])")
        #expect(glints[4] < 0 && glints[0] > 0, "low at \(glints[4]), high at \(glints[0])")
        #expect(run(PianoKeys.leaveSeconds + 6 * PianoKeys.fadeSeconds, piano: 0.1)[2] < 0.01)
        var off = PianoKeys()
        for _ in 0..<600 {
            #expect(off.step(Self.heard(piano: 0.9), dt: dt, amount: 0) == .zero)
        }
    }
}
