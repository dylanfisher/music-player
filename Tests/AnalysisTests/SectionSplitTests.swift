import Foundation
import Testing

@testable import Analysis

/// A long section read again on its own (ADR 0494), on generated feature curves: the whole
/// track's pass joins these into one part.
@Suite struct SectionSplitTests {
    static let frameSeconds = 0.1
    static let dimensions = SongMapBuilder.profileDimensions

    /// Feature curves of `duration` seconds, each frame's intensity and band profile from
    /// `at(seconds)`, with seeded noise of `noise` on both and a steady beat's hits.
    struct Curves {
        var profiles: [Float] = []
        var intensity: [Float] = []
        var hitRate: [Float] = []
        var level: [Float] = []
        let duration: Double

        init(
            duration: Double, noise: Float = 0,
            at: (Double) -> (intensity: Float, profile: (Int) -> Float)
        ) {
            self.duration = duration
            var random = SeededRandom(seed: 7)
            let count = Int(duration / frameSeconds)
            for frame in 0..<count {
                let (value, profile) = at(Double(frame) * frameSeconds)
                func noisy(_ value: Float) -> Float {
                    noise == 0 ? value : value + noise * (Float(random.next() % 2001) / 1000 - 1)
                }
                intensity.append(min(max(noisy(value), 0), 1))
                level.append(min(max(value, 0), 1))
                hitRate.append(3)
                for dimension in 0..<dimensions { profiles.append(noisy(profile(dimension))) }
            }
        }

        var sections: [SongSection] {
            SectionFinder.sections(
                profiles: profiles, dimensions: SectionSplitTests.dimensions,
                intensity: intensity, hitRate: hitRate, level: level,
                frameSeconds: SectionSplitTests.frameSeconds, durationSeconds: duration,
                beat: TrackBeat(grid: nil, spans: nil), allowsDrops: true)
        }
    }

    struct SeededRandom {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 33
        }
    }

    /// A 12 s break whose energy falls while its bands barely change, then returns hard, in
    /// the middle of 200 s: a break and then a drop.
    @Test func aBreakAndReturnInALongSectionIsSplitThere() {
        let curves = Curves(duration: 200) { seconds in
            let inBreak = seconds >= 96 && seconds < 108
            return (inBreak ? 0.35 : 0.8, { _ in inBreak ? 0.495 : 0.5 })
        }
        let sections = curves.sections
        #expect(sections.map(\.kind) == [.main, .breakdown, .drop], "\(sections)")
        guard sections.count == 3 else { return }
        #expect(abs(sections[1].startSeconds - 96) <= 1, "\(sections[1])")
        #expect(abs(sections[2].startSeconds - 108) <= 1, "\(sections[2])")
    }

    /// A slow swell from 0.45 to 0.8 over 120 to 150 s, in 240 s whose bands hold: a part
    /// starts in the swell, more intense than the one before.
    @Test func aSlowSwellInALongSectionIsSplitAtTheSwell() {
        let curves = Curves(duration: 240) { seconds in
            let rise = Float(min(max((seconds - 120) / 30, 0), 1))
            return (0.45 + 0.35 * rise, { _ in 0.5 })
        }
        let sections = curves.sections
        #expect(sections.count == 2, "\(sections)")
        guard sections.count == 2 else { return }
        #expect((120...150).contains(sections[1].startSeconds), "\(sections[1])")
        #expect(sections[1].intensity - sections[0].intensity >= 0.2, "\(sections)")
    }

    /// The riff changes at 100 s, half the bands up and half down, at the same intensity:
    /// the whole track's merge joins parts alike in intensity, the long section's doesn't.
    @Test func aRiffChangeAtTheSameIntensityIsSplitThere() {
        let curves = Curves(duration: 200) { seconds in
            let second = seconds >= 100
            return (
                0.7, { dimension in 0.5 + (second ? 0.1 : -0.1) * (dimension % 2 == 0 ? 1 : -1) }
            )
        }
        let sections = curves.sections
        #expect(sections.count == 2, "\(sections)")
        guard sections.count == 2 else { return }
        #expect(abs(sections[1].startSeconds - 100) <= 1, "\(sections[1])")
    }

    /// A long steady groove after a quiet intro, with noise on its intensity and bands, stays
    /// one part: the long section's pass splits at changes, not at its own noise.
    @Test func aSteadyLongSectionWithNoiseStaysWhole() {
        let curves = Curves(duration: 240, noise: 0.03) { seconds in
            seconds < 20 ? (0.1, { _ in 0.1 }) : (0.8, { _ in 0.6 })
        }
        let sections = curves.sections
        #expect(sections.map(\.startSeconds) == [0, 20], "\(sections)")
    }
}
