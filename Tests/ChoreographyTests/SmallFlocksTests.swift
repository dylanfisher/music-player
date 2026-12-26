import Testing
import simd

@testable import Choreography

/// The flocks of their own as the director leans them (ADR 0603).
struct SmallFlocksTests {
    private static func run(
        seed: UInt32, look: Int = 0, calm: Float = 0, intensity: Float = 1, lever: Float = 1,
        seconds: Float = 20,
        _ each: (Int, SmallFlocks.Frame) -> Void = { _, _ in }
    ) -> SmallFlocks {
        var flocks = SmallFlocks()
        for frame in 0..<Int(seconds * 60) {
            flocks.step(
                changes: look, seed: seed, energy: 0.8, calm: calm, intensity: intensity,
                kickSize: frame % 30 == 0 ? 1 : 0, bands: SIMD2(0.5, 0.5), lever: lever,
                dt: 1.0 / 60)
            each(frame, flocks.frame)
        }
        return flocks
    }

    @Test func aLeverOf0LetsNoneBe() {
        #expect(Self.run(seed: 3, lever: 0).frame == SmallFlocks.Frame())
    }

    /// Some tracks have none and some many, and a seed always draws the same.
    @Test func eachTrackLeansItsOwnWay() {
        let open = (1...40).map { Self.run(seed: $0).frame.open }
        #expect(open.count { $0 < 0.05 } >= 6 && open.count { $0 > 0.6 } >= 6, "\(open)")
        #expect(Self.run(seed: 9).frame == Self.run(seed: 9).frame)
    }

    /// Their light keeps under the body's by the live intensity, whatever the mood reads.
    @Test func quietMusicDimsThem() {
        #expect(Self.run(seed: 5, seconds: 1).frame.quiet == 0)
        #expect(Self.run(seed: 5, intensity: 0.3, seconds: 1).frame.quiet == 1)
        #expect(Self.run(seed: 5, calm: 1, seconds: 1).frame.quiet == 1)
    }

    /// One kick reaches the flocks at times and strengths of their own, and calm music throws none.
    @Test func eachAnswersInItsOwnTime() {
        var first = [Int: Int]()
        let flocks = Self.run(seed: 5) { frame, now in
            guard frame >= 1140, frame < 1170 else { return }
            for (index, answer) in now.answers.enumerated()
            where answer.x > 0.35 * now.tempers[index].kick && first[index] == nil {
                first[index] = frame - 1140
            }
        }
        #expect(first.count == SmallFlocks.most)
        #expect(Set(first.values).count > 6, "\(first)")
        let most = flocks.frame.tempers.map(\.size).max()! / flocks.frame.tempers.map(\.size).min()!
        #expect(most > 1.8)
        var thrown: Float = 0
        _ = Self.run(seed: 5, calm: 1) { _, now in
            thrown = max(thrown, now.answers.map(\.x).max() ?? 0)
        }
        #expect(thrown == 0)
    }
}
