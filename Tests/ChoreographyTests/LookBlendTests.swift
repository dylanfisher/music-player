import Testing

@testable import Choreography

/// A longer blend of looks now and then (`LookBlend`).
@Suite struct LookBlendTests {
    static func lengths(
        lever: Float, calm: Float, reason: LookDirector.Reason = .section, mingle: Bool = false,
        trackSeconds: Float = 120
    ) -> [Float] {
        (0..<2000).map {
            LookBlend.lengthened(
                3, reason: reason, mingle: mingle, lever: lever, calm: calm,
                trackSeconds: trackSeconds, beat: 0.5, beats: $0)
        }
    }

    /// At 0 every change keeps its length, as before Long Blend.
    @Test func atZeroEveryChangeKeepsItsLength() {
        for calm: Float in [0, 0.5, 1] {
            #expect(Self.lengths(lever: 0, calm: calm, trackSeconds: 5).allSatisfy { $0 == 3 })
        }
    }

    /// At the default some changes blend over 10 to 24 s, more on calm music and in the
    /// opening; a mingle, a burst and N never do.
    @Test func atTheDefaultSomeChangesBlendLonger() {
        let lever = Float(TuningValues().float(.lookBlend))
        func share(_ lengths: [Float]) -> Float {
            Float(lengths.filter { $0 > 3 }.count) / Float(lengths.count)
        }
        let hard = Self.lengths(lever: lever, calm: 0)
        let calm = Self.lengths(lever: lever, calm: 1)
        let opening = Self.lengths(lever: lever, calm: 0, trackSeconds: 10)
        #expect(share(hard) > 0.05 && share(hard) < share(calm), "\(share(hard)) \(share(calm))")
        #expect(share(opening) > share(hard) * 1.5, "\(share(opening))")
        #expect(calm.filter { $0 > 3 }.allSatisfy { LookBlend.seconds.contains($0) })
        #expect(Self.lengths(lever: lever, calm: 1, mingle: true).allSatisfy { $0 == 3 })
        for reason in [LookDirector.Reason.burst, .hand, .cut] {
            #expect(Self.lengths(lever: lever, calm: 1, reason: reason).allSatisfy { $0 == 3 })
        }
    }
}
